import CoreGraphics

/// 오려 낸 상품을 그리기 전에 한 번 검사한다.
/// 잘못 오린 상품은 모든 장면에 그대로 얹히므로, 그린 뒤에 검사하면 장면 수만큼 버려지고 다시 그려도 또 떨어진다.
enum CutCheck {
    /// 한 번에 검사하는 상품의 수. 보낼 사진이 많으면 답이 늦고 작은 조각을 놓친다.
    private static let most = 4

    /// 자리마다 쓸 만하게 오린 것. 모두 잘못 오려졌으면 그 자리는 빠진다. AI가 답하지 못하면 오린 그대로 쓴다.
    static func pick(_ items: [CopyWriter.Look.Item], in photos: [CGImage]) async -> [CopyWriter.Look.Item: PrintedProduct] {
        let cuts = items.compactMap { item in (item: item, choices: PrintedProduct.choices(photos[item.photo], box: item.box)) }.filter { !$0.choices.isEmpty }
        // 잘 오려진 것부터 검사한다.
        let asked = cuts.sorted { $0.choices[0].score > $1.choices[0].score }.prefix(most)
        guard !asked.isEmpty else { return [:] }
        // 검사하지 못하면 점수가 높은 것만 오린 그대로 쓴다.
        let asIs = Dictionary(cuts.filter { $0.choices[0].isWhole }.map { ($0.item, $0.choices[0]) }, uniquingKeysWith: { a, _ in a })
        struct Reply: Codable { struct One: Codable { var product: Int; var seen: String; var best: Int; var left: String; var flaw: String }; var products: [One] }
        var images: [CGImage] = [], list: [String] = [], numbers: [[Int]] = []
        for (n, cut) in asked.enumerated() {
            guard let original = ImageEngine.crop(photos[cut.item.photo], to: cut.item.box) else { return asIs }
            let samples = cut.choices.compactMap { $0.sample() }
            guard samples.count == cut.choices.count else { return asIs }
            images.append(original)
            let first = images.count + 1
            images += samples
            numbers.append(Array(first..<first + samples.count))
            list.append("상품 \(n + 1): 실제 사진 \(first - 1)번, 오린 것 \(numbers[n].map { "\($0)번" }.joined(separator: ", "))")
        }
        let prompt = """
        사진에서 상품만 오려 낸 결과를 검사합니다. 오린 것은 연두색 바탕에 놓았고, 광고에 그대로 얹을 것입니다. 명령 실행이나 파일 읽기는 하지 말고 바로 답하세요.
        \(list.joined(separator: "\n"))

        상품마다 실제 사진과 견주어 답하세요. 둘레를 따라가며 살피고, 상품 안쪽의 틈도 살피세요.
        - seen: 번호를 고르기 전에, 오린 것마다 왼쪽, 오른쪽, 위, 아래 끝과 안쪽 틈에 무엇이 딸려 왔거나 지워졌는지 번호와 함께 모두 100자 이내로 적으세요. 예: "3번 왼쪽에 잘린 컵, 4번 깨끗함, 5번 뚜껑이 지워짐".
        - best: 광고에 쓸 수 있게 깨끗이 오려진 것의 번호. 여러 개면 상품이 빠짐없이 남고 딸려 온 것이 가장 적은 것. 상품의 큰 부분이 지워졌거나 엉뚱한 것만 남아 모두 쓸 수 없으면 0.
        - 흠이 되는 것: 옆에 있던 그릇, 소품, 사람의 손이나 옷, 머리카락의 조각이 붙어 있음. 낱개나 다른 상자가 잘려 일부만 남아 있음(함께 파는 것이어도 잘렸으면 쓸 수 없음). 상품의 뚫린 틈에 옛 배경이 남아 있음(연두색이 보여야 할 곳에 다른 색이 보임). 상품의 한 부분이 지워졌거나 뜯겼거나 잘렸음.
        - 상품에 본래 있는 무늬, 그림, 투명한 부품, 손잡이, 끈, 함께 파는 낱개는 딸려 온 것이 아닙니다. 이것이 지워진 것을 고르지 마세요.
        - 크게 확대해야 보이는 가장자리의 거친 선이나 옅은 테두리는 괜찮습니다. 사진 속 그늘과 낱개가 놓인 자리가 실제 사진과 다른 것도 괜찮습니다.
        - left: 고른 것에 남은 흠의 크기. "none"은 흠이 없음. "tiny"는 아주 작은 점이나 가는 조각만 남아 광고에서 거의 눈에 띄지 않음. "plain"은 구매자가 바로 알아볼 만큼 보임.
        - flaw: best가 0이거나 left가 "plain"일 때만 까닭을 한 문장(해요체, 30자 이내)으로 적고, 아니면 빈 문자열.
        - product에는 상품 번호를 적고, 하나도 빠뜨리지 마세요.
        """
        let schema = Schema.object([("products", Schema.array(Schema.object([("product", Schema.integer), ("seen", Schema.string), ("best", Schema.integer), ("left", Schema.string), ("flaw", Schema.string)])))])
        guard let reply: Reply = try? await CopyWriter.ask(prompt, schema: schema, photos: images, side: Studio.checkSide) else { return asIs }
        var picked = asIs, spotless: Set<CopyWriter.Look.Item> = []
        for (n, cut) in asked.enumerated() {
            guard let one = reply.products.first(where: { $0.product == n + 1 }) else { continue }
            if let i = numbers[n].firstIndex(of: one.best) {
                // 눈에 띄는 흠이 남았으면 그려도 검사에서 떨어진다.
                picked[cut.item] = one.left == "plain" ? nil : cut.choices[i]
                if one.left == "none" { spotless.insert(cut.item) }
            } else if one.best == 0 { picked[cut.item] = nil }
            CommandLog.note("[오린 상품 검사] 사진 \(cut.item.photo + 1): \(numbers[n]) 가운데 \(one.best)(\(one.left)) \(one.flaw) / \(one.seen)")
        }
        // 같은 상품을 깨끗하게 오린 것이 따로 있으면, 조금이라도 남은 것은 쓰지 않는다. 여러 상품이 찍힌 사진이면 `text`가 상품마다 다르다.
        let clean = Set(spotless.map(\.text))
        // 검사하지 못한 것은, 같은 상품을 검사해 둔 것이 있으면 쓰지 않는다.
        let seen = Set(asked.map(\.item)), good = Set(seen.filter { picked[$0] != nil }.map(\.text))
        return picked.filter { seen.contains($0.key) ? spotless.contains($0.key) || !clean.contains($0.key.text) : !good.contains($0.key.text) }
    }
}
