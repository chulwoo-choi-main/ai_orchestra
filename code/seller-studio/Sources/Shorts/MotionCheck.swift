import CoreGraphics
import Vision

/// 동영상으로 만들어도 되는 사진인지, 만든 동영상을 써도 되는지 본다.
extension Motion {
    /// 실제 사람이 찍힌 등록 사진은 움직이지 않는다. 그 사람이 하지 않은 행동을 만들지 않기 위해서다.
    static func holdsPerson(_ image: CGImage) -> Bool {
        let body = VNDetectHumanRectanglesRequest(), face = VNDetectFaceRectanglesRequest()
        body.upperBodyOnly = true
        try? VNImageRequestHandler(cgImage: image).perform([body, face])
        return (body.results ?? []).contains { $0.confidence > 0.6 } || (face.results ?? []).contains { $0.confidence > 0.6 }
    }

    /// 글자가 여러 군데 적힌 사진인지. 동영상 모델은 작은 글자를 뭉갠다.
    static func holdsText(_ image: CGImage) -> Bool {
        let text = VNRecognizeTextRequest()
        text.recognitionLanguages = ["ko-KR", "en-US"]
        text.usesLanguageCorrection = false
        try? VNImageRequestHandler(cgImage: image).perform([text])
        return (text.results ?? []).filter { ($0.topCandidates(1).first.map { $0.confidence >= 0.3 && $0.string.count >= 2 }) ?? false }.count >= 3
    }

    /// 사진에 보이는 손의 수와, 사람이나 손이 보이는지.
    static func people(_ image: CGImage) -> (hands: Int, any: Bool) {
        let hand = VNDetectHumanHandPoseRequest()
        hand.maximumHandCount = 4
        try? VNImageRequestHandler(cgImage: image).perform([hand])
        let hands = (hand.results ?? []).filter { $0.confidence > 0.6 }.count
        return (hands, hands > 0 || holdsPerson(image))
    }

    /// 두 사진이 같은 자리에서 찍은 것처럼 닮았는지. 장소가 다른 사진끼리 변하게 하면 상품이 녹는 것처럼 보인다.
    static func alike(_ a: CGImage, _ b: CGImage) -> Bool {
        func features(_ image: CGImage) -> VNFeaturePrintObservation? {
            let request = VNGenerateImageFeaturePrintRequest()
            try? VNImageRequestHandler(cgImage: image).perform([request])
            return request.results?.first
        }
        var distance: Float = 1
        guard let a = features(a), let b = features(b), (try? a.computeDistance(&distance, to: b)) != nil else { return false }
        return distance < 0.42
    }

    /// 손이 없던 사진을 움직인 동영상에 손이 생겼는지. 이런 손은 대개 뭉개져 있다. 맥이 바로 찾는다.
    static func grewHand(_ clip: Clip, _ files: [URL]) -> Bool {
        guard clip.images.count == 1, !clip.people, let first = files.first.flatMap(CGImage.load), people(first).hands == 0 else { return false }
        return [0.25, 0.42, 0.58, 0.75, 1].contains { CGImage.load(files[Int(Double(files.count - 1) * $0)]).map { people($0).hands > 0 } ?? false }
    }

    /// 물잔을 들고 가만히 있어야 할 사람이 입을 벌려 말하는 것처럼 보이는지. 영양 상품에서는 먹어 본 사람의 말로 보인다. 맥이 바로 찾는다.
    static func isTalking(_ clip: Clip, _ files: [URL]) -> Bool {
        guard clip.people, clip.acts || clip.product != nil, files.count > 1, let first = files.first.flatMap(CGImage.load).flatMap(mouth) else { return false }
        if clip.acts {
            // 음식을 베어 물 때는 입을 벌리는 것이 맞고, 마실 때는 컵에 가려 잠깐 벌린 것처럼 재어진다. 오래 벌리고 있을 때만 말하는 것으로 본다.
            if clip.text.contains(#/(?i)\b(bites?|eats?|spoon|fork|chopsticks)\b/#) { return false }
            let tall = stride(from: 2, to: files.count, by: 4).compactMap { CGImage.load(files[$0]).flatMap(mouth) }
            return Double(tall.filter { $0 - min(first, 0.02) > 0.028 }.count) > Double(tall.count) * 0.3
        }
        return stride(from: 2, to: files.count, by: 3).contains { CGImage.load(files[$0]).flatMap(mouth).map { $0 - first > 0.028 } ?? false }
    }

    /// 가장 큰 얼굴의 입이 벌어진 높이. 얼굴 높이를 1로 본다.
    private static func mouth(_ image: CGImage) -> CGFloat? {
        let request = VNDetectFaceLandmarksRequest()
        try? VNImageRequestHandler(cgImage: image).perform([request])
        let face = (request.results ?? []).max { $0.boundingBox.height < $1.boundingBox.height }
        guard let ys = face?.landmarks?.innerLips?.normalizedPoints.map(\.y), let low = ys.min(), let high = ys.max() else { return nil }
        return high - low
    }

    /// 상품이 뭉개지거나 다른 물건이 된 동영상의 번호와 까닭. 검사하지 못하면 nil.
    static func wrong(_ clips: [(number: Int, files: [URL], clip: Clip)], product: String) async throws -> [Int: String]? {
        struct Reply: Codable { struct Item: Codable { var number: Int; var ok: Bool; var reason: String }; var items: [Item] }
        guard !clips.isEmpty else { return [:] }
        let sheets = clips.compactMap { sheet($0.files, $0.clip.product) }
        guard sheets.count == clips.count else { return nil }
        let prompt = """
        광고 영상에 쓸 짧은 동영상을 검사합니다. 첨부 이미지 한 장이 동영상 하나이고, 왼쪽부터 시간 순서대로 뽑은 화면 5개입니다. 명령 실행이나 파일 읽기는 하지 말고 바로 답하세요.
        상품: \(product)
        \(clips.enumerated().map { "\($0.offset + 1)번: \($0.element.clip.acts ? "사람이 상품을 쓰는 동작 장면. 맨 왼쪽이 시작, 맨 오른쪽이 끝이라 팔과 고개와 상품이 움직이고 물잔 같은 소품이 나타나는 것은 괜찮습니다. 손이나 팔이 셋 이상이거나, 손가락이 녹거나, 얼굴이 다른 사람처럼 바뀌거나, 표정이 일그러지거나, 손이 팔에서 떨어지거나 사라지거나, 머리나 상품이 화면 밖으로 잘려 나가거나, 상품의 모양이나 색이 바뀌면 false입니다. 물잔에 든 물이 붉거나 짙은 색이어서 술처럼 보여도 false입니다. 빠른 움직임으로 조금 흐린 것은 괜찮습니다" : $0.element.clip.images.count > 1 ? "판매자가 등록한 사진(맨 왼쪽)에서 다른 등록 사진(맨 오른쪽)으로 변하는 장면. 두 사진의 색과 모양이 다른 것은 판매자가 보여 주려는 변화이므로 괜찮습니다. 가운데 화면 3개만 봅니다" : "맨 왼쪽 화면이 움직이는 장면. 상품을 보는 각도가 바뀌어 맨 왼쪽에서 안 보이던 옆면, 뒷면, 바닥이 드러나면 지어낸 모습이므로 false입니다")" }.joined(separator: "\n"))
        - 맨 왼쪽 화면은 이미 확인을 마쳤으므로 늘 맞습니다. 상품 설명과 달라 보여도 따지지 않습니다. 그 뒤 움직이는 동안 새로 생긴 문제만 봅니다.
        - ok: 새로 생긴 문제가 없으면 true.
        - 다음이면 false: 상품이 뭉개지거나 녹거나 다른 물건이 됨, 맨 왼쪽과 견주어 상품의 색, 무늬, 얼굴, 부품 수가 달라짐, 없던 글자나 로고가 생김, 사람의 얼굴, 입, 손가락이 조금이라도 일그러지거나 뭉개지거나 개수가 달라짐, 손이나 도구가 음식이나 상품과 녹아 붙음, 없던 손이나 사람이 나타남, 상품이 화면에서 거의 사라짐.
        - 카메라가 움직여 크기와 자리가 달라지거나 가장자리가 조금 잘린 것, 음식을 집어 먹어 줄어든 것, 김과 빛의 변화는 괜찮습니다.
        - reason: 까닭을 짧은 한 문장으로. number는 위의 번호. 하나도 빠뜨리지 마세요.
        """
        let schema = Schema.object([("items", Schema.array(Schema.object([("number", Schema.integer), ("ok", Schema.bool), ("reason", Schema.string)])))])
        do {
            let reply: Reply = try await CopyWriter.ask(prompt, schema: schema, photos: sheets)
            var bad: [Int: String] = [:]
            for item in reply.items where !item.ok && clips.indices.contains(item.number - 1) {
                bad[clips[item.number - 1].number] = item.reason
                CommandLog.note("[동영상 탈락] \(item.number)번: \(item.reason)")
            }
            return bad
        } catch is CancellationError { throw CancellationError() } catch { return nil }
    }

    private static func sheet(_ files: [URL], _ kept: CGImage?) -> CGImage? {
        let shots = (0..<5).compactMap { CGImage.load(files[$0 * (files.count - 1) / 4]).map { Footage.keep(kept, on: $0) }?.scaled(maxSide: 420) }
        guard shots.count == 5, let ctx = makeContext(shots[0].width * 5, shots[0].height) else { return nil }
        for (i, shot) in shots.enumerated() { ctx.draw(shot, in: CGRect(x: i * shot.width, y: 0, width: shot.width, height: shot.height)) }
        return ctx.makeImage()
    }
}
