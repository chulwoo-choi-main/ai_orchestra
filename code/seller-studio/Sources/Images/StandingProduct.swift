import CoreGraphics

/// 위에서 찍은 컵을 사람 장면에 쓸 수 있게 먼저 세워 그리기.
extension ShotPainter {
    /// 컵만 두 장 그려 검사하고, 통과한 것을 오려 낸다. 통과한 것이 없으면 비어 있고, 그때는 장면마다 새로 그린다.
    func standing() async throws -> [Cutout] {
        // "product"라고만 적으면 입구가 찌그러진다. 무엇인지 적고, 색이 짙어지지 않게 밝은 곳에 둔다.
        let name = look?.text.prefix { $0 != ":" }.description ?? "cup"
        let scene = "The same \(name) standing on a round white cafe table, softly blurred bright empty cafe behind, even soft daylight."
        let shot = Shot(key: "standing", scene: scene, text: "쇼핑몰에 올릴 제품 사진. 위에서 찍은 컵을 탁자에 세워 옆모습이 보이게 한 것. 손잡이의 수와 모양, 몸통 모양, 색이 사진과 같아야 함",
                        ratio: 1, space: "The whole product is large and sharp in the center, fully inside the frame with a margin on every side.", solo: true)
        let work = ImageEngine.Job(scene: scene, space: shot.space, width: 768, height: 768)
        guard let prompt = try await ImageEngine.prompts([work], product: product, photos: photos).first else { return [] }
        let numbers = try await [painter.add(work, prompt: prompt), painter.add(work, prompt: prompt)]
        var made: [CGImage] = []
        for number in numbers { if let image = try await Self.finished(number, color: color, painter: painter) { made.append(image) } }
        guard !made.isEmpty else { return [] }
        let review = try await Illustrator.inspect(made.map { (shot, $0) }, items: made.map { _ in nil }, name: title, scenes: made.map { _ in scene }, product: product, photos: photos)
        // 상품을 화면 한가운데에 그렸으므로 가장자리만 빼고 오린다.
        return review.passed.sorted { $0.key < $1.key }.prefix(1).compactMap {
            var cup = PrintedProduct($0.value, box: CGRect(x: 0.05, y: 0.05, width: 0.9, height: 0.9))
            cup?.shrink = 0.72
            return cup.map { .init(item: nil, product: $0) }
        }
    }
}
