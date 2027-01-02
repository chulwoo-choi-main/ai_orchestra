import CoreGraphics
import Foundation

/// 숏폼 장면과 상세페이지 구역마다 설명에 맞는 이미지를 새로 만들고, 등록한 사진을 정해진 자리에 놓는다.
extension Studio {
    /// 문구를 쓰고 이미지를 만든다. 문구를 쓰는 동안 이미지 모델을 미리 켜 두고, 이미지를 그리는 동안 문구를 사실과 대조한다. `fast`면 떨어진 이미지를 다시 그리지 않는다.
    /// `after`는 문구를 쓰기 전에 끝나야 하는 일(비교)이고, 찾은 사실을 더한 상품 정보를 돌려주면 그것으로 문구를 대조한다. 그동안에도 상품 모습을 읽고 이미지를 미리 그린다.
    static func create<Copy: SellingCopy>(info: ProductInfo, photos: [CGImage], fast: Bool = false, step: @escaping @Sendable (String) -> Void,
                                          after: @escaping @Sendable () async throws -> ProductInfo? = { nil },
                                          write: @escaping @Sendable () async throws -> Copy) async throws -> (copy: Copy, images: [String: Asset]) {
        @Sendable func finish(_ draft: Copy, _ draw: () async throws -> Drawn) async throws -> (Copy, [String: Asset]) {
            async let checked = WorkLog.step("문구 사실 확인") {
                try await draft.checked(info: after() ?? info, photos: photos)
            }
            step("3/4 설명에 어울리는 이미지 \(draft.shots.count)장을 만들고 있어요")
            let real = draft.placed(photos.map { Asset(image: $0, staged: false) })
            let made = try result(draft.shots.isEmpty ? Drawn() : try await WorkLog.step("이미지 \(draft.shots.count)장 그리기와 검사", draw), of: draft.shots, photos: photos, placed: real)
            step("4/4 문구가 사실과 맞는지 확인하고 있어요")
            var copy = try await checked
            copy.checkItems = made.notes + copy.checkItems
            var images = made.images
            if var short = copy as? ShortsCopy {
                let dropped = short.dropStill(&images)
                if dropped > 0 {
                    // 빠진 자리를 사진으로 채웠다는 알림은 이제 맞지 않는다.
                    copy.checkItems.removeAll { $0.contains("등록한 사진을 한 번 더 썼어요") || $0.contains("맞지 않아 뺐어요") }
                    copy.checkItems.insert("사람이 쓰는 장면 \(dropped)개는 상품이나 손이 실제와 달라 보여서 영상에서 뺐어요.", at: 0)
                    short.checkItems = copy.checkItems
                }
                // 새로 그리지 못한 장면은 글자만 남기지 않고 등록한 사진으로 채운다.
                let empty = short.shots.map(\.key).filter { images[$0] == nil }
                for (n, key) in empty.enumerated() { images[key] = Asset(image: photos[n % photos.count], staged: false) }
                if !empty.isEmpty { copy.checkItems.insert("새로 그리지 못한 장면 \(empty.count)개에는 등록한 사진을 한 번 더 썼어요.", at: 0); short.checkItems = copy.checkItems }
                short.dropSilent(&images)
                if let short = short as? Copy { copy = short }
            }
            return (copy, images)
        }
        @Sendable func compose() async throws -> Copy {
            _ = try await after()
            step("2/4 이 상품만의 디자인과 문구를 정하고 있어요\n1분쯤 걸려요")
            return try await WorkLog.step("디자인과 문구", write)
        }
        if ImageEngine.isInstalled {
            return try await ImageEngine.open(photos: photos) { painter in
                // 부품 색을 잘못 적으면 모든 이미지가 틀리므로, 문구를 쓰는 동안 상품 모습만 따로 자세히 읽는다.
                // 상품 모습을 알면 어디에나 어울리는 이미지부터 그려 두어, 문구를 기다리는 동안 모델이 놀지 않게 한다.
                async let ready = { () async throws -> (look: CopyWriter.Look?, spares: [Int]) in
                    guard let look = await CopyWriter.look(photos: photos, info: info) else { return (nil, []) }
                    // 글자가 인쇄된 상품은 장면마다 자리를 맞춰 놓아야 해서 미리 그려 두지 않는다.
                    return (look, look.prints.isEmpty ? try await spares(look, photos: photos, painter: painter) : [])
                }()
                var written = try await compose()
                let made = try await ready
                let isPrinted = made.look?.prints.isEmpty == false, isFood = HealthFood(info, name: written.productName) != nil, isLive = (written as? ShortsCopy)?.isLive == true
                if isPrinted {
                    written.putWordsOnTop()
                    if var short = written as? ShortsCopy, isLive { short.standBehind(food: isFood); if let short = short as? Copy { written = short } }
                }
                if isPrinted, !isLive, var short = written as? ShortsCopy {
                    await CopyWriter.matchStill(&short, food: isFood, plain: made.look?.hasPlain == true)
                    if let short = short as? Copy { written = short }
                }
                let draft = written, shots = isPrinted && isFood && !isLive ? withPeople(draft.shots) : draft.shots, product = made.look?.text ?? draft.productEnglish
                return try await finish(draft) { try await ShotPainter.paint(shots, spares: made.spares, product: product, name: draft.productName, look: made.look, photos: photos, painter: painter, fast: fast, step: step) }
            }
        }
        let draft = try await compose()
        return try await finish(draft) { try await order(draft.shots, concept: draft.concept, name: draft.productName, photos: photos, step: step) }
    }

    private static func result(_ result: Drawn, of shots: [Shot], photos: [CGImage], placed: [String: Asset]) throws -> (images: [String: Asset], notes: [String]) {
        var notes: [String] = [], result = result
        // 첫 화면이 비면 팔리는 페이지가 되지 않는다. 색이나 비율만 조금 다른 이미지가 있으면 쓰고 알린다.
        if let first = shots.first, result.images[first.key] == nil, let near = result.nearFirst {
            result.images[first.key] = near
            notes.append("첫 이미지는 색이나 비율이 실제 상품과 조금 다를 수 있어요. 올리기 전에 꼭 견주어 보고, 다르면 빼거나 다시 만들어 주세요.")
        }
        // 등록한 사진으로 몰래 대신하지 않고 알린다.
        if result.images.isEmpty, !shots.isEmpty, placed.isEmpty { throw AppError("설명에 어울리는 새 이미지를 만들지 못했어요. \(result.reasons.first.map { "까닭: \($0) " } ?? "")다시 시도해 주세요. \(photoOnly)") }
        if result.images.count < shots.count, !result.isUncut {
            notes.append("이미지 \(shots.count)장 중 \(shots.count - result.images.count)장은 상품이나 설명과 맞지 않아 뺐어요.")
        }
        let acts = shots.filter { $0.action != nil }
        if !acts.isEmpty, acts.allSatisfy({ result.images[$0.key] == nil || result.real.contains($0.key) }) {
            notes.append("상품을 \(acts.contains { $0.action == .eat } ? "먹는" : "쓰는") 모습은 상품이 달라 보여 넣지 못했어요. [숏폼 생성]을 다시 눌러 보세요.")
        }
        if result.isUncut { notes.append("올린 사진에서 상품만 깨끗하게 오려 낼 수 없어서 새 이미지를 거의 만들지 않았어요. 흰 배경에 상품만 크게 나온 사진을 함께 넣으면 더 많이 만들어요.") }
        if result.isCovered { notes.append("상품이 다른 물건에 가려져 있거나 잘려 있어서, 새 이미지에서는 상품의 글자가 다를 수 있어요. 상품 전체가 보이는 사진을 넣으면 글자를 그대로 옮겨요.") }
        if !result.printed.isEmpty {
            notes.append("상품에 적힌 글자가 바뀌지 않도록, 새 이미지에서도 사진 속 상품은 그대로 두고 배경만 새로 만들었어요.\(acts.isEmpty || result.hasPeople ? "" : " 사람이 들거나 쓰는 장면은 상품을 놓은 모습으로 바꿨어요.")")
            if result.hasPeople { notes.append("이미지 속 사람은 AI가 지어낸 인물이에요. 실제 구매자나 사용 후기처럼 소개하지 마세요.") }
            if result.printed.contains(where: \.isSmall) { notes.append(PrintedProduct.smallNote) }
        } else if shots.contains(where: { $0.ending != nil }) {
            notes.append("영상 속 사람은 AI가 지어낸 인물이에요. 실제 구매자나 사용 후기처럼 소개하지 마세요. 손에 든 상품이 실제와 같은지도 확인해 주세요.")
        } else if result.guessed || photos.count == 1 {
            // 사진이 한 장이면 다른 면은 짐작할 수밖에 없다.
            notes.append("등록한 사진에 안 보이는 부분을 AI가 짐작해 그린 이미지가 있을 수 있어요. 실제 상품과 같은지 확인해 주세요. 옆모습처럼 다른 각도의 사진을 함께 등록하면 더 정확해져요.")
        }
        if result.real.count > result.cropped { notes.append("새로 그린 이미지 \(result.real.count - result.cropped)장이 상품과 달라서, 그 자리에는 등록한 사진을 한 번 더 썼어요.") }
        let drawn = result.images.map { ($0.key, Asset(image: $0.value, staged: !result.real.contains($0.key), matte: result.mattes[$0.key], ending: result.real.contains($0.key) ? nil : result.endings[$0.key])) }
        return (placed.merging(drawn) { real, _ in real }, notes)
    }

    struct Drawn { var images: [String: CGImage] = [:]; var real: Set<String> = []; var nearFirst: CGImage?; var guessed = false; var reasons: [String] = []
        /// 사진 속 상품을 그대로 얹었으면 그 상품들.
        var printed: [PrintedProduct] = []
        var isCovered = false
        /// 글자가 있는 상품인데 깨끗하게 오려 낼 수 있는 사진이 없는지.
        var isUncut = false
        /// 상품 곁에 사람을 그린 이미지가 있는지.
        var hasPeople = false
        /// 이미지마다 사진 속 상품이 놓인 자리.
        var mattes: [String: CGImage] = [:]
        /// 사람이 동작을 마친 모습.
        var endings: [String: CGImage] = [:]
        /// 글자가 있는 부분을 처음부터 등록한 사진에서 잘라 쓴 수.
        var cropped = 0
    }

    /// 문구가 나오기 전에 그려 두는 이미지. 마무리 장면이나, 두 번 떨어져 비게 된 자리에 쓴다.
    private static func spares(_ look: CopyWriter.Look, photos: [CGImage], painter: ImageEngine.Painter) async throws -> [Int] {
        let scenes = ["The same product alone as the clear hero in a bright, tidy real-life setting that suits it, soft daylight from the side, front three-quarter view",
                      "The same product alone on a plain, simple surface against a softly lit pale wall, gentle natural shadow, front view, slightly closer",
                      "The same product alone on a light wooden table beside a bright window with thin white curtains, airy soft daylight, seen from slightly farther away"]
        let jobs = scenes.enumerated().map { ImageEngine.Job(scene: $0.element, space: "Product large as the hero, fully inside the frame.", width: 640, height: 640, item: look.pick($0.element, turn: $0.offset).item) }
        var numbers: [Int] = []
        for (job, prompt) in zip(jobs, try await ImageEngine.prompts(jobs, product: look.text, photos: photos)) { numbers.append(try await painter.add(job, prompt: prompt)) }
        return numbers
    }

    static let photoOnly = "[비교·연출 이미지]를 끄면 등록한 사진으로 만들 수 있어요."

    /// 새 이미지를 쓰지 않을 때 등록한 사진만으로 채운다.
    static func fallback(_ copy: ShortsCopy, photos: [Asset]) -> [String: Asset] {
        // 자리가 정해지지 않은 장면에는 같은 사진을 다시 보여 줘도 된다.
        copy.placed(photos).merging(copy.shots.enumerated().map { ($0.element.key, photos[$0.offset % photos.count]) }) { real, _ in real }
    }
    static func fallback(_ copy: DetailCopy, photos: [Asset]) -> [String: Asset] {
        // 페이지에서는 같은 사진이 되풀이되면 어색하다. 첫 화면에만 대표 사진을 한 번 더 쓴다.
        copy.placed(photos).merging(["hero": photos[0]]) { real, _ in real }
    }
}
