import CoreGraphics
import Foundation

/// 이 맥의 이미지 모델로 장면을 그린다. 그리는 동안 먼저 나온 이미지를 검사하고, 빠진 장면은 고칠 점을 붙여 바로 다시 맡긴다.
struct ShotPainter {
    /// 이미지 한 장이 지금 어디까지 왔는지.
    enum Progress { case queued, redo, checking, done, dropped }
    private enum Event { case drawn(Int, CGImage?), checked([Int], Studio.Review), planned([Int: String]) }
    private typealias Group = ThrowingTaskGroup<Event, Error>

    private let shots: [Shot], product: String?, title: String, look: CopyWriter.Look?, photos: [CGImage], painter: ImageEngine.Painter
    /// 빠르게 만들 때는 다시 그리지 않고 등록한 사진으로 채운다.
    private let fast: Bool
    private var color: RGB? { look?.color }
    private var heading: String { shots.contains(where: \.solo) ? "제품 이미지" : "3/4 설명에 어울리는 이미지" }
    /// 미리 그려 둔 이미지의 번호.
    private var spares: [Int]
    /// 떨어진 장면에 아직 쓰지 않은 등록 사진.
    private var unused: [Int]
    private var jobs: [ImageEngine.Job] = [], prompts: [String] = []
    /// 장면마다 몇 번째 그리는지, 실제로 그린 장면, 지금 상태.
    private var tries: [Int], used: [String], states: [Progress]
    /// 검사를 기다리는 이미지와, 장면 검토가 끝나야 그릴 자리.
    private var waiting: [(Int, CGImage)] = [], held: [Int] = []
    private var drawing = 0, checking = 0
    /// 지금까지 다시 그린 장수. 한 장에 20초쯤 걸리는데 거듭 그려도 거의 못 살리므로 한도를 둔다.
    private var redrawn = 0
    private var result = Studio.Drawn()

    static func paint(_ shots: [Shot], spares: [Int], product: String?, name title: String, look: CopyWriter.Look?, photos: [CGImage], painter: ImageEngine.Painter, fast: Bool = false, step: @escaping @Sendable (String) -> Void) async throws -> Studio.Drawn {
        var work = ShotPainter(shots: shots, spares: spares, product: product, title: title, look: look, photos: photos, painter: painter, fast: fast)
        return try await work.run(step)
    }

    private init(shots: [Shot], spares: [Int], product: String?, title: String, look: CopyWriter.Look?, photos: [CGImage], painter: ImageEngine.Painter, fast: Bool) {
        self.fast = fast
        (self.shots, self.spares, self.product, self.title, self.look, self.photos, self.painter) = (shots, spares, product, title, look, photos, painter)
        unused = Array(photos.indices)
        tries = [Int](repeating: 1, count: shots.count)
        used = shots.map(\.scene)
        states = [Progress](repeating: .queued, count: shots.count)
    }

    private mutating func run(_ step: @escaping @Sendable (String) -> Void) async throws -> Studio.Drawn {
        jobs = shots.indices.map { job($0, shots[$0].scene) }
        prompts = try await ImageEngine.prompts(jobs, product: product, photos: photos)
        return try await withThrowingTaskGroup(of: Event.self) { group in
            try await begin(in: &group)
            step(Self.progress(states, title: heading))
            while let event = try await group.next() {
                switch event {
                case .planned(let scenes): try await planned(scenes, in: &group)
                case .drawn(let i, let image): try await drawn(i, image, in: &group)
                case .checked(let batch, let review): try await checked(batch, review, in: &group)
                }
                check(in: &group)
                step(Self.progress(states, title: heading))
            }
            return result
        }
    }

    // MARK: 일이 끝날 때마다

    private mutating func begin(in group: inout Group) async throws {
        // 미리 그린 이미지는 뒤쪽 자리부터 쓰고, 한 장은 떨어진 자리에 쓰려고 남긴다.
        var filled: Set<Int> = []
        for i in shots.indices.reversed() where i >= 3 && spares.count > 1 && useSpare(i, in: &group) { filled.insert(i) }
        held = shots.indices.filter { !filled.contains($0) }
        // 그리기 어려운 장면을 그린 뒤에 버리지 않도록, 그리기 전에 장면을 모두 살펴 쉬운 장면으로 바꾼다. 그동안 사람도 동작도 없는 쉬운 장면부터 그려 모델이 놀지 않게 한다.
        group.addTask { [shots, title, product, photos] in .planned(shots.contains(where: \.solo) ? [:] : try await Studio.plan(shots, name: title, product: product, photos: photos)) }
        let easy = Array(held.filter { $0 > 0 && !Studio.isHard(shots[$0].scene) }.prefix(2))
        held.removeAll { easy.contains($0) }
        for i in easy { try await draw(i, in: &group) }
    }

    /// 장면 검토가 끝나면 기다리던 장면을 그린다.
    private mutating func planned(_ scenes: [Int: String], in group: inout Group) async throws {
        for (i, scene) in scenes where held.contains(i) { jobs[i] = job(i, scene) }
        let changed = scenes.keys.filter { held.contains($0) }
        for (i, prompt) in zip(changed, try await ImageEngine.prompts(changed.map { jobs[$0] }, product: product, photos: photos)) { prompts[i] = prompt }
        let next = held
        held = []
        for i in next { try await draw(i, in: &group) }
    }

    private mutating func drawn(_ i: Int, _ image: CGImage?, in group: inout Group) async throws {
        drawing -= 1
        if let image, image.brightness < (shots[i].dark ? 0.04 : 0.22), tries[i] < 2, !fast {
            // 상품이 안 보일 만큼 어두우면 묻지 않고 바로 다시 그린다.
            FailedImages.save(image, .init(product: title, scene: used[i], reason: "너무 어두워 상품이 잘 보이지 않아요.", parts: "", same: 0))
            tries[i] += 1
            try await draw(i, in: &group, fix: "\(jobs[i].scene) Bright daylight exposure, the whole room and product evenly and clearly lit, no dark shadows.")
        } else if let image {
            waiting.append((i, image))
            states[i] = .checking
        } else {
            result.reasons.append("이미지를 그리지 못했어요.")
            drop(i)
        }
    }

    private mutating func checked(_ batch: [Int], _ review: Studio.Review, in group: inout Group) async throws {
        checking -= 1
        result.guessed = result.guessed || review.guessed
        for (n, i) in batch.enumerated() {
            if let image = review.passed[n] {
                result.images[shots[i].key] = image
                states[i] = .done
                continue
            }
            result.reasons.append(review.reasons[n] ?? "")
            if i == 0, let near = review.near[n] { result.nearFirst = near }
            if fast {
                if i == 0 || !useReal(i) { drop(i) }
                continue
            }
            // 떨어진 장면은 등록한 사진으로 바로 채운다. 사진마다 한 번만 더 쓰고, 다 썼거나 사진으로 대신할 수 없는 첫 장면은 한 번, 먹거나 쓰는 모습은 하나도 못 건졌을 때만 두 번까지 다시 그린다.
            // 그래도 안 되면 미리 그려 둔 이미지를 쓰고, 그것도 안 맞으면 글로 채운다.
            if tries[i] == 1, i > 0, shots[i].action == nil, useReal(i) { continue }
            // 설명이 붙은 작은 사진은 한 장 빠져도 구역이 남으므로, 다시 그릴 몫을 첫 장면과 큰 사진에 남긴다.
            let free = i == 0 || shots[i].solo || (shots[i].action != nil && !shots[i].captioned)
            // 세 번째까지 그려도 대개 떨어지고 1분 넘게 걸린다. 쓰는 모습이 다른 장면에 이미 나왔으면 두 번에서 멈춘다.
            let shown = shots.indices.contains { $0 != i && shots[$0].action != nil && states[$0] == .done && !result.real.contains(shots[$0].key) }
            let more = free || redrawn < Settings.redraws - (shots[i].captioned ? 1 : 0)
            if more, tries[i] < (shots[i].action == nil || shown ? 2 : 3) { tries[i] += 1; redrawn += free ? 0 : 1; try await draw(i, in: &group, fix: review.fixes[n] ?? "") } else if tries[i] < 9 {
                tries[i] = 9
                if !useSpare(i, in: &group) { drop(i) }
            } else { drop(i) }
        }
    }

    // MARK: 할 일

    private func job(_ i: Int, _ scene: String) -> ImageEngine.Job {
        let shot = shots[i], size = Studio.size(shot), chosen = look?.pick(scene, turn: i), wanted = chosen?.scene ?? scene
        // 색 이름이 없으면 회색으로 바래고, "slate blue"처럼 자세히 적어도 바랜다. 큰 색 이름만 넣어 그리고 진한 정도는 나중에 맞춘다.
        let scene = color?.family.map { name in
            wanted.replacing(#/^The same ((light|dark|deep|pale|soft|bright|muted|matte|glossy|navy|green|blue|purple|gray|grey|mint|olive|teal|slate|denim|sky|steel|dusty)([- ](?=\w)))*/#) { _ in "The same \(name) " }
        } ?? wanted
        let spare = shot.action != .eat && ImageEngine.hasPerson(scene) ? size.1 / 7 / 16 * 16 : 0
        return ImageEngine.Job(scene: scene, space: shot.space, width: size.0, height: size.1 + spare, item: chosen?.item, spare: spare, part: shot.part, action: shot.action, dark: shot.dark)
    }

    /// 그린 이미지를 받아 얼굴 쪽을 자르고 색을 맞춘다.
    private static func finished(_ number: Int, spare: Int = 0, color: RGB?, person: Bool = false, painter: ImageEngine.Painter) async throws -> CGImage? {
        let image = try await painter.image(number).map { ImageEngine.headless($0, spare: spare) }
        guard let color, let image else { return image }
        // 옅은 색은 살갗과 비슷해서, 사람이나 손이 보이는 장면은 손대지 않는다.
        return color.saturation < 0.35 && color.saturation > 0.08 && color.luminance > 0.3 ? (person ? image : image.matched(to: color)) : image.toned(to: color)
    }

    private mutating func draw(_ i: Int, in group: inout Group, fix: String = "") async throws {
        // 다시 그릴 때는 검사에서 받은 더 쉬운 장면으로 바꾼다. 첫 장면은 비워 둘 수 없으므로 마지막에는 가장 단순한 장면으로 그린다.
        // 먹는 모습을 고친 장면에 먹는 행동이 없으면 또 떨어지므로 처음 장면을 다시 그린다.
        // 쓰는 모습을 고친 장면에 사람이 빠지면 "소파에서 꼬옥" 같은 설명과 어긋나므로 이때도 처음 장면을 다시 그린다.
        let lost = switch shots[i].action {
        case .eat: !fix.contains(#/(?i)\b(eat|eating|bite|chopsticks|spoon|fork|sip|drinking)\b/#)
        case .use: ImageEngine.hasPerson(jobs[i].scene) && !fix.contains(#/(?i)\b(adult|person|hands?|palms?|arms?|shoulder|lap|wearing|worn)\b/#)
        case nil: false
        }
        let fix = lost ? "" : fix
        let korean = #/[가-힣]/#, name = product?.trimmed ?? ""
        // 가까이 찍은 장면은 전체 모습으로 바꾸지 않고, 같은 장면을 더 가까이 그린다.
        let scene = shots[i].part != nil || (shots[i].solo && (fix.isEmpty || fix.contains(korean))) ? jobs[i].scene : shots[i].action != nil ? (fix.isEmpty || fix.contains(korean) ? jobs[i].scene : fix) : fix.isEmpty || fix.contains(korean) ? CopyWriter.plainScene : fix
        if tries[i] > 1 {
            // 사람이 빠지거나 들어가면 그릴 크기도 달라진다.
            let item = jobs[i].item
            jobs[i] = job(i, scene)
            jobs[i].item = item
            jobs[i].part = shots[i].part?.closer
        }
        let prompt = tries[i] == 1 ? prompts[i]
            : ImageEngine.prompt(jobs[i], scene: scene, product: name.isEmpty || name.contains(korean) ? "the product in the reference image." : name)
        let number = try await painter.add(jobs[i], prompt: prompt)
        used[i] = tries[i] == 1 ? jobs[i].scene : scene
        drawing += 1
        states[i] = tries[i] > 1 ? .redo : .queued
        let spare = jobs[i].spare, person = shots[i].action != nil || ImageEngine.hasPerson(used[i]) || used[i].contains(#/(?i)\b(hands?|palms?|fingers?|fingertips?|arms?)\b/#)
        // 어두운 장면의 상품을 밝은 사진의 색에 맞추면 합성한 것처럼 떠 보인다.
        let dark = shots[i].dark
        group.addTask { [color, painter] in .drawn(i, try await Self.finished(number, spare: spare, color: dark ? nil : color, person: person, painter: painter)) }
    }

    /// 미리 그려 둔 이미지를 이 자리에 쓴다. 정사각형이라 아주 길거나 넓은 자리에는 쓰지 않는다.
    private mutating func useSpare(_ i: Int, in group: inout Group) -> Bool {
        guard !spares.isEmpty, shots[i].part == nil, shots[i].action == nil, !shots[i].captioned, (0.75...1.4).contains(shots[i].ratio) else { return false }
        let number = spares.removeFirst()
        used[i] = "미리 그려 둔 이미지"
        drawing += 1
        states[i] = .checking
        group.addTask { [color, painter] in .drawn(i, try await Self.finished(number, color: color, painter: painter)) }
        return true
    }

    /// 등록한 사진을 이 자리에 맞게 잘라 쓴다. 상품이 잘릴 자리거나 사진이 작으면 쓰지 않는다.
    private mutating func useReal(_ i: Int) -> Bool {
        let shot = shots[i]
        // 사진 밑에 "카페에서"처럼 때와 장소를 적는 자리에 다른 사진을 넣으면 설명과 어긋난다.
        if shot.captioned || shot.solo { return false }
        if let part = shot.part?.cut(from: photos, ratio: shot.ratio) { result.images[shot.key] = part } else {
            guard shot.part == nil, let n = unused.first(where: { n in
                let rect = ShortsRenderer.productCrop(photos[n], preferred: shot.ratio)
                return min(rect.width, rect.height) >= 400 && abs(rect.width / rect.height / shot.ratio - 1) < 0.15
            }), let image = photos[n].cropping(to: ShortsRenderer.productCrop(photos[n], preferred: shot.ratio)) else { return false }
            unused.removeAll { $0 == n }
            result.images[shot.key] = image
        }
        result.real.insert(shot.key)
        states[i] = .done
        return true
    }

    /// 더 만들지 않을 자리. 첫 장면은 조금 다른 이미지라도 있으면 그것을 쓴다.
    private mutating func drop(_ i: Int) {
        // 가까이 찍은 장면은 등록한 사진의 같은 부분이 상품 모습 그대로다.
        if result.images[shots[i].key] == nil, let real = shots[i].part?.cut(from: photos, ratio: shots[i].ratio) {
            result.images[shots[i].key] = real
            result.real.insert(shots[i].key)
            states[i] = .done
            return
        }
        states[i] = i == 0 && result.nearFirst != nil ? .done : .dropped
    }

    /// 몇 장씩 모아 검사한다. 더 그릴 것이 없으면 남은 것을 바로 검사한다.
    private mutating func check(in group: inout Group) {
        while checking < 3, !waiting.isEmpty, waiting.count >= Studio.checkBatch || (drawing == 0 && held.isEmpty) {
            let batch = Array(waiting.prefix(Studio.checkBatch))
            waiting.removeFirst(batch.count)
            checking += 1
            let items = batch.map { jobs[$0.0].item }, scenes = batch.map { used[$0.0] }, made = batch.map { (shots[$0.0], $0.1) }, order = batch.map(\.0)
            group.addTask { [title, product, photos] in .checked(order, try await Studio.inspect(made, items: items, name: title, scenes: scenes, product: product, photos: photos)) }
        }
    }

    /// 진행 문구. 장수를 모두 더하면 언제나 전체와 같다. 이 맥에서는 한 번에 한 장씩 그리므로 나머지는 대기로 센다.
    static func progress(_ states: [Progress], title: String = "3/4 설명에 어울리는 이미지") -> String {
        func count(_ state: Progress) -> Int { states.filter { $0 == state }.count }
        let redo = count(.redo), left = count(.queued) + redo
        let parts = [(count(.done), "완성"), (count(.checking), "검사 중"), (min(left, 1), "그리는 중"), (left - 1, "대기"), (count(.dropped), "제외")]
        let line = parts.filter { $0.0 > 0 }.map { "\($0.0)장 \($0.1)" }.joined(separator: " · ")
        return "\(title) \(states.count)장을 만들고 있어요\n\(line)" + (redo > 0 ? "\n상품이나 설명과 맞지 않은 \(redo)장은 다시 그려요" : "")
    }
}
