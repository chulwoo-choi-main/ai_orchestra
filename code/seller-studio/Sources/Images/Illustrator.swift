import CoreGraphics
import Foundation

/// 숏폼 장면과 상세페이지 구역마다 설명에 맞는 이미지를 새로 만든다. 등록한 사진은 상품 생김새를 알려 주는 참고로만 쓴다.
extension Studio {
    /// 문구를 쓰고 이미지를 만든다. 문구를 쓰는 동안 이미지 모델을 미리 켜 두고, 이미지를 그리는 동안 문구를 사실과 대조한다.
    static func create<Copy: SellingCopy>(info: ProductInfo, photos: [CGImage], step: @escaping @Sendable (String) -> Void,
                                          write: @escaping @Sendable () async throws -> Copy) async throws -> (copy: Copy, images: [String: Asset]) {
        @Sendable func finish(_ draft: Copy, _ draw: () async throws -> Drawn) async throws -> (Copy, [String: Asset]) {
            async let checked = draft.checked(info: info, photos: photos)
            step("3/4 설명에 어울리는 이미지 \(draft.shots.count)장을 만들고 있어요")
            let made = try result(try await draw(), of: draft.shots, photos: photos)
            step("4/4 문구가 사실과 맞는지 확인하고 있어요")
            var copy = try await checked
            copy.checkItems = made.notes + copy.checkItems
            var images = made.images
            if var short = copy as? ShortsCopy {
                short.dropSilent(&images)
                if let short = short as? Copy { copy = short }
            }
            return (copy, images)
        }
        step("2/4 이 상품만의 디자인과 문구를 정하고 있어요\n1분쯤 걸려요")
        if ImageEngine.isInstalled {
            return try await ImageEngine.open(photos: photos) { painter in
                // 부품 색을 잘못 적으면 모든 이미지가 틀리므로, 문구를 쓰는 동안 상품 모습만 따로 자세히 읽는다.
                // 상품 모습을 알면 어디에나 어울리는 이미지부터 그려 두어, 문구를 기다리는 동안 모델이 놀지 않게 한다.
                async let ready = { () async throws -> (look: CopyWriter.Look?, spares: [Int]) in
                    guard let look = await CopyWriter.look(photos: photos, info: info) else { return (nil, []) }
                    return (look, try await spares(look, photos: photos, painter: painter))
                }()
                let draft = try await write(), made = try await ready, product = made.look?.text ?? draft.productEnglish
                return try await finish(draft) { try await ShotPainter.paint(draft.shots, spares: made.spares, product: product, name: draft.productName, look: made.look, photos: photos, painter: painter, step: step) }
            }
        }
        let draft = try await write()
        return try await finish(draft) { try await order(draft.shots, concept: draft.concept, name: draft.productName, photos: photos, step: step) }
    }

    private static func result(_ result: Drawn, of shots: [Shot], photos: [CGImage]) throws -> (images: [String: Asset], notes: [String]) {
        var notes: [String] = [], result = result
        // 첫 화면이 비면 팔리는 페이지가 되지 않는다. 색이나 비율만 조금 다른 이미지가 있으면 쓰고 알린다.
        if let first = shots.first, result.images[first.key] == nil, let near = result.nearFirst {
            result.images[first.key] = near
            notes.append("첫 이미지는 색이나 비율이 실제 상품과 조금 다를 수 있어요. 올리기 전에 꼭 견주어 보고, 다르면 빼거나 다시 만들어 주세요.")
        }
        // 등록한 사진으로 몰래 대신하지 않고 알린다.
        if result.images.isEmpty { throw AppError("설명에 어울리는 새 이미지를 만들지 못했어요. \(result.reasons.first.map { "까닭: \($0) " } ?? "")다시 시도해 주세요. \(photoOnly)") }
        if result.images.count < shots.count {
            notes.append("이미지 \(shots.count)장 중 \(shots.count - result.images.count)장은 상품이나 설명과 맞지 않아 뺐어요.")
        }
        let acts = shots.filter { $0.action != nil }
        if !acts.isEmpty, acts.allSatisfy({ result.images[$0.key] == nil || result.real.contains($0.key) }) {
            notes.append("상품을 \(acts.contains { $0.action == .eat } ? "먹는" : "쓰는") 모습은 상품이 달라 보여 넣지 못했어요. [숏폼 생성]을 다시 눌러 보세요.")
        }
        // 사진이 한 장이면 다른 면은 짐작할 수밖에 없다.
        if result.guessed || photos.count == 1 {
            notes.append("등록한 사진에 안 보이는 부분을 AI가 짐작해 그린 이미지가 있을 수 있어요. 실제 상품과 같은지 확인해 주세요. 옆모습처럼 다른 각도의 사진을 함께 등록하면 더 정확해져요.")
        }
        if !result.real.isEmpty { notes.append("가까이 찍은 이미지 \(result.real.count)장은 새로 그린 것이 상품과 달라서, 등록한 사진의 그 부분을 그대로 썼어요.") }
        return (Dictionary(uniqueKeysWithValues: result.images.map { ($0.key, Asset(image: $0.value, staged: !result.real.contains($0.key))) }), notes)
    }

    struct Drawn { var images: [String: CGImage] = [:]; var real: Set<String> = []; var nearFirst: CGImage?; var guessed = false; var reasons: [String] = [] }

    /// 문구가 나오기 전에 그려 두는 이미지. 마무리 장면이나, 두 번 떨어져 비게 된 자리에 쓴다.
    private static func spares(_ look: CopyWriter.Look, photos: [CGImage], painter: ImageEngine.Painter) async throws -> [Int] {
        let scenes = ["The same product alone as the clear hero in a bright, tidy real-life setting that suits it, soft daylight from the side, front three-quarter view",
                      "The same product alone on a plain, simple surface against a softly lit pale wall, gentle natural shadow, front view, slightly closer"]
        let jobs = scenes.enumerated().map { ImageEngine.Job(scene: $0.element, space: "Product large as the hero, fully inside the frame.", width: 640, height: 640, item: look.pick($0.element, turn: $0.offset).item) }
        var numbers: [Int] = []
        for (job, prompt) in zip(jobs, try await ImageEngine.prompts(jobs, product: look.text, photos: photos)) { numbers.append(try await painter.add(job, prompt: prompt)) }
        return numbers
    }

    static let photoOnly = "[비교·연출 이미지]를 끄면 등록한 사진으로 만들 수 있어요."

    /// 새 이미지를 쓰지 않을 때 등록한 사진을 구역에 한 번씩만 놓는다.
    static func fallback(_ copy: ShortsCopy, photos: [Asset]) -> [String: Asset] {
        // 영상은 같은 사진을 다른 움직임으로 다시 보여 줘도 된다.
        Dictionary(uniqueKeysWithValues: copy.shots.enumerated().map { ($0.element.key, photos[$0.offset % photos.count]) })
    }
    static func fallback(_ copy: DetailCopy, photos: [Asset]) -> [String: Asset] {
        Dictionary(uniqueKeysWithValues: zip(copy.shots.map(\.key), photos))
    }
}
