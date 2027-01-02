import CoreGraphics
import Foundation

/// 이 맥의 이미지 모델로 장면을 그린다. 그리는 동안 먼저 나온 이미지를 검사하고, 빠진 장면은 고칠 점을 붙여 바로 다시 맡긴다.
struct ShotPainter {
    /// 이미지 한 장이 지금 어디까지 왔는지.
    enum Progress { case queued, redo, checking, done, dropped }
    enum Event { case drawn(Int, CGImage?), checked([Int], Illustrator.Review), planned([Int: String]), ended(Int, turn: Int, CGImage?) }
    typealias Group = ThrowingTaskGroup<Event, Error>

    let shots: [Shot], product: String?, title: String, look: ProductLook?, photos: [CGImage], painter: ImageEngine.Painter
    /// 빠르게 만들 때는 다시 그리지 않고 등록한 사진으로 채운다.
    let fast: Bool
    /// 글자가 인쇄된 상품을 오려 둔 것. 장면마다 차례대로 쓴다.
    let printed: [PrintedProduct]
    /// 글자가 없는 상품을 오려 둔 것. 새로 그린 상품이 틀린 장면(`pinned`)에서만 쓴다.
    var cutouts: [Cutout]
    struct Cutout { let item: ProductLook.Item?; let product: PrintedProduct; var hangs = false }
    var pinned: Set<Int> = []
    var color: RGB? { look?.color }
    var heading: String { shots.contains(where: \.solo) ? "제품 이미지" : "3/4 설명에 어울리는 이미지" }
    /// 미리 그려 둔 이미지의 번호.
    var spares: [Int]
    /// 떨어진 장면에 아직 쓰지 않은 등록 사진.
    var unused: [Int]
    var jobs: [ImageEngine.Job] = [], prompts: [String] = []
    /// 장면마다 몇 번째 그리는지, 실제로 그린 장면, 지금 상태.
    var tries: [Int], used: [String], states: [Progress]
    /// 검사를 기다리는 이미지와, 장면 검토가 끝나야 그릴 자리.
    var waiting: [(Int, CGImage)] = [], held: [Int] = []
    var drawing = 0, checking = 0
    /// 지금까지 다시 그린 장수. 한 장에 20초쯤 걸리는데 거듭 그려도 거의 못 살리므로 한도를 둔다.
    var redrawn = 0
    var result = Illustrator.Drawn()

    static func paint(_ shots: [Shot], spares: [Int], product: String?, name title: String, look: ProductLook?, photos: [CGImage], painter: ImageEngine.Painter, fast: Bool = false, step: @escaping @Sendable (String) -> Void) async throws -> Illustrator.Drawn {
        var work = ShotPainter(shots: shots, spares: spares, product: product, title: title, look: look, photos: photos, painter: painter, fast: fast)
        return try await work.run(step)
    }

    private init(shots: [Shot], spares: [Int], product: String?, title: String, look: ProductLook?, photos: [CGImage], painter: ImageEngine.Painter, fast: Bool) {
        self.fast = fast
        printed = look?.printed(in: photos) ?? []
        cutouts = printed.isEmpty && shots.contains(where: \.solo) ? look?.cutouts(in: photos) ?? [] : []
        (self.shots, self.spares, self.product, self.title, self.look, self.photos, self.painter) = (shots, spares, product, title, look, photos, painter)
        unused = Array(photos.indices)
        result.printed = printed
        result.isCovered = look?.isCovered == true
        result.isUncut = look?.cannotCut(in: photos) == true
        tries = [Int](repeating: 1, count: shots.count)
        used = shots.map(\.scene)
        states = [Progress](repeating: .queued, count: shots.count)
    }

    private mutating func run(_ step: @escaping @Sendable (String) -> Void) async throws -> Illustrator.Drawn {
        if cutouts.isEmpty, printed.isEmpty, look?.isFromAbove == true, shots.contains(where: { $0.solo && $0.person != nil }) {
            cutouts = try await standing()
            result.guessed = true
        }
        // 사람 앞에 놓기만 하는 상품은 새로 그릴 까닭이 없다. 새로 그리면 눈이나 뿔의 수가 바뀌곤 한다.
        // 얼굴과 잔무늬가 많은 피규어도 그렇다. 새로 그린 것은 거의 다 떨어지고 결국 오린 상품으로 다시 그리게 된다.
        // 흰 배경은 오린 상품을 놓기만 하면 배경이 완전한 흰색이 된다.
        pinned = Set(shots.indices.filter { shots[$0].solo && (shots[$0].space.contains("pure white") || shots[$0].person.map { !$0.isWearing } ?? (look?.isIntricate == true)) && cutout($0).map { !$0.hangs } == true })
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
                case .ended(let i, let turn, let image): if turn == tries[i] { result.endings[shots[i].key] = image }
                }
                check(in: &group)
                let moving = shots.contains { $0.ending != nil } ? "\n동영상에 쓸, 동작을 마친 모습도 장면마다 한 장씩 더 그려요" : ""
                step(Self.progress(states, title: heading) + moving)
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
        let kept = shots.indices.filter { jobs[$0].printed != nil }
        group.addTask { [shots, title, product, photos] in
            // 사람이 쓰는 장면은 사람을 빼거나 얼굴을 가리게 고치지 않는다.
            if shots.contains(where: \.solo) || (kept.isEmpty && shots.contains { $0.ending != nil }) { return .planned([:]) }
            if kept.isEmpty { return .planned(try await Illustrator.plan(shots, name: title, product: product, photos: photos)) }
            return .planned(try await Illustrator.restage(shots, kept, name: title, photos: photos))
        }
        let easy = Array(held.filter { $0 > 0 && jobs[$0].printed == nil && !Illustrator.isHard(shots[$0].scene) }.prefix(2))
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
            // 검사하는 동안 모델이 놀지 않게, 동작을 마친 모습을 바로 이어 그린다.
            try await drawEnding(i, from: image, in: &group)
        } else {
            result.reasons.append("이미지를 그리지 못했어요.")
            drop(i)
        }
    }

    private mutating func checked(_ batch: [Int], _ review: Illustrator.Review, in group: inout Group) async throws {
        checking -= 1
        result.guessed = result.guessed || review.guessed
        for (n, i) in batch.enumerated() {
            if let image = review.passed[n] {
                result.images[shots[i].key] = image
                if shots[i].person != nil { result.hasPeople = true }
                result.mattes[shots[i].key] = jobs[i].printed?.matte(for: image)
                states[i] = .done
                continue
            }
            result.reasons.append(review.reasons[n] ?? "")
            result.endings[shots[i].key] = nil
            if i == 0, let near = review.near[n] { result.nearFirst = near }
            // 글자가 있는 상품은 배경만 틀린 것이므로 다시 그리면 대개 살아난다.
            if jobs[i].printed != nil, !shots[i].solo, tries[i] < 3 {
                tries[i] += 1
                let fix = review.fixes[n] ?? ""
                try await draw(i, in: &group, fix: fix.isEmpty ? jobs[i].scene : fix)
                continue
            }
            // 사람이 쓰는 장면을 사진으로 바꾸면 영상의 뜻이 없어지므로, 빠르게 만들 때도 한 번은 다시 그린다.
            if fast, shots[i].ending == nil || tries[i] > 1 {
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
            if more, tries[i] < (shots[i].person != nil ? 3 : shots[i].action == nil || shown ? 2 : 3) {
                tries[i] += 1
                redrawn += free ? 0 : 1
                // 같은 상품을 다시 그려도 같은 곳이 또 틀린다. 사진 속 상품을 그대로 두고 나머지만 그린다.
                if shots[i].solo, cutout(i) != nil { pinned.insert(i) }
                try await draw(i, in: &group, fix: review.fixes[n] ?? "")
            } else if tries[i] < 9 {
                tries[i] = 9
                if !useSpare(i, in: &group) { drop(i) }
            } else { drop(i) }
        }
    }

    // MARK: 검사와 진행 문구

    /// 몇 장씩 모아 검사한다. 더 그릴 것이 없으면 남은 것을 바로 검사한다.
    private mutating func check(in group: inout Group) {
        while checking < 3, !waiting.isEmpty, waiting.count >= Illustrator.checkBatch || (drawing == 0 && held.isEmpty) {
            let batch = Array(waiting.prefix(Illustrator.checkBatch))
            waiting.removeFirst(batch.count)
            checking += 1
            let items = batch.map { jobs[$0.0].item }, scenes = batch.map { i, _ in [used[i], jobs[i].person?.act ?? ""].filter { !$0.isEmpty }.joined(separator: " Person: ") }, made = batch.map { n, image in var shot = shots[n]; if jobs[n].printed != nil { (shot.kept, shot.action) = (true, nil) }; return (shot, image) }, order = batch.map(\.0)
            group.addTask { [title, product, photos, look] in .checked(order, try await Illustrator.inspect(made, items: items, name: title, scenes: scenes, product: product, photos: photos, isFigure: look?.isIntricate == true)) }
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
