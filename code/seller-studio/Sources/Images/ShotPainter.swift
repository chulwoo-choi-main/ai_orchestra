import CoreGraphics
import Foundation

/// 이 맥의 이미지 모델로 장면을 그린다. 그리는 동안 먼저 나온 이미지를 검사하고, 빠진 장면은 고칠 점을 붙여 바로 다시 맡긴다.
struct ShotPainter {
    /// 이미지 한 장이 지금 어디까지 왔는지.
    enum Progress { case queued, redo, checking, done, dropped }
    private enum Event { case drawn(Int, CGImage?), checked([Int], Studio.Review), planned([Int: String]) }
    private typealias Group = ThrowingTaskGroup<Event, Error>

    private let shots: [Shot], product: String?, title: String, look: CopyWriter.Look?, photos: [CGImage], painter: ImageEngine.Painter
    private var color: RGB? { look?.color }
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
    private var result = Studio.Drawn()

    static func paint(_ shots: [Shot], spares: [Int], product: String?, name title: String, look: CopyWriter.Look?, photos: [CGImage], painter: ImageEngine.Painter, step: @escaping @Sendable (String) -> Void) async throws -> Studio.Drawn {
        var work = ShotPainter(shots: shots, spares: spares, product: product, title: title, look: look, photos: photos, painter: painter)
        return try await work.run(step)
    }

    private init(shots: [Shot], spares: [Int], product: String?, title: String, look: CopyWriter.Look?, photos: [CGImage], painter: ImageEngine.Painter) {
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
            step(Self.progress(states))
            while let event = try await group.next() {
                switch event {
                case .planned(let scenes): try await planned(scenes, in: &group)
                case .drawn(let i, let image): try await drawn(i, image, in: &group)
                case .checked(let batch, let review): try await checked(batch, review, in: &group)
                }
                check(in: &group)
                step(Self.progress(states))
            }
            return result
        }
    }

    // MARK: 일이 끝날 때마다

    private mutating func begin(in group: inout Group) async throws {
        for i in shots.indices {
            if i == shots.count - 1, i >= 3, useSpare(i, in: &group) { continue }
            held.append(i)
        }
        // 그리기 어려운 장면을 그린 뒤에 버리지 않도록, 그리기 전에 장면을 모두 살펴 쉬운 장면으로 바꾼다. 그동안 사람도 동작도 없는 쉬운 장면부터 그려 모델이 놀지 않게 한다.
        group.addTask { [shots, title, product, photos] in .planned(try await Studio.plan(shots, name: title, product: product, photos: photos)) }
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
        if let image, image.brightness < 0.22, tries[i] < 2 {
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
            // 떨어진 장면은 등록한 사진으로 바로 채운다. 사진마다 한 번만 더 쓰고, 다 썼거나 사진으로 대신할 수 없는 첫 장면과 쓰는 모습은 한 번만 다시 그린다.
            // 그래도 안 되면 미리 그려 둔 이미지를 쓰고, 그것도 안 맞으면 글로 채운다.
            if tries[i] == 1, i > 0, shots[i].action == nil, useReal(i) { continue }
            if tries[i] < 2 { tries[i] += 1; try await draw(i, in: &group, fix: review.fixes[n] ?? "") } else if tries[i] < 9 {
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
        return ImageEngine.Job(scene: scene, space: shot.space, width: size.0, height: size.1 + spare, item: chosen?.item, spare: spare, part: shot.part, action: shot.action)
    }

    /// 그린 이미지를 받아 얼굴 쪽을 자르고 색을 맞춘다.
    private static func finished(_ number: Int, spare: Int = 0, color: RGB?, painter: ImageEngine.Painter) async throws -> CGImage? {
        let image = try await painter.image(number).map { ImageEngine.headless($0, spare: spare) }
        return color.flatMap { image?.toned(to: $0) } ?? image
    }

    private mutating func draw(_ i: Int, in group: inout Group, fix: String = "") async throws {
        // 다시 그릴 때는 검사에서 받은 더 쉬운 장면으로 바꾼다. 첫 장면은 비워 둘 수 없으므로 마지막에는 가장 단순한 장면으로 그린다.
        let korean = #/[가-힣]/#, name = product?.trimmed ?? ""
        // 가까이 찍은 장면은 전체 모습으로 바꾸지 않고, 같은 장면을 더 가까이 그린다.
        let scene = shots[i].part != nil ? jobs[i].scene : shots[i].action != nil ? (fix.isEmpty || fix.contains(korean) ? jobs[i].scene : fix) : fix.isEmpty || fix.contains(korean) ? CopyWriter.plainScene : fix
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
        let spare = jobs[i].spare
        group.addTask { [color, painter] in .drawn(i, try await Self.finished(number, spare: spare, color: color, painter: painter)) }
    }

    /// 미리 그려 둔 이미지를 이 자리에 쓴다. 정사각형이라 아주 길거나 넓은 자리에는 쓰지 않는다.
    private mutating func useSpare(_ i: Int, in group: inout Group) -> Bool {
        guard !spares.isEmpty, shots[i].part == nil, shots[i].action == nil, (0.75...1.4).contains(shots[i].ratio) else { return false }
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
    static func progress(_ states: [Progress]) -> String {
        func count(_ state: Progress) -> Int { states.filter { $0 == state }.count }
        let redo = count(.redo), left = count(.queued) + redo
        let parts = [(count(.done), "완성"), (count(.checking), "검사 중"), (min(left, 1), "그리는 중"), (left - 1, "대기"), (count(.dropped), "제외")]
        let line = parts.filter { $0.0 > 0 }.map { "\($0.0)장 \($0.1)" }.joined(separator: " · ")
        return "3/4 설명에 어울리는 이미지 \(states.count)장을 만들고 있어요\n\(line)" + (redo > 0 ? "\n상품이나 설명과 맞지 않은 \(redo)장은 다시 그려요" : "")
    }
}
