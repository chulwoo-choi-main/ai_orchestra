import CoreGraphics

/// 새로 그린 장소의 빛을 재서, 그 자리에 얹을 상품의 밝기를 정한다.
enum SceneLight {
    /// 그림을 `cover`와 같은 크기로 줄인 점들(파랑, 초록, 빨강, 투명도 순서).
    private static func pixels(_ image: CGImage, like cover: CGImage) -> [UInt8]? {
        guard let ctx = makeContext(cover.width, cover.height) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: cover.width, height: cover.height))
        guard let px = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        return (0..<cover.height).flatMap { y in (0..<cover.width * 4).map { px[y * ctx.bytesPerRow + $0] } }
    }

    /// 배경이 어두운 정도(0~1). 보통 밝기의 장소는 0이다.
    static func dimness(of drawn: CGImage, outside cover: CGImage) -> CGFloat {
        guard let px = pixels(drawn, like: cover), let inside = pixels(cover, like: cover) else { return 0 }
        var sum = 0.0, count = 0.0
        for i in stride(from: 0, to: px.count, by: 4) where inside[i + 1] < 5 { sum += Double(px[i + 2]) * 0.3 + Double(px[i + 1]) * 0.59 + Double(px[i]) * 0.11; count += 1 }
        return count > 0 ? min(1, max(0, 1.25 - sum / count / 80)) : 0
    }

    /// 빛이 오는 쪽. 왼쪽이면 -1, 오른쪽이면 1에 가깝다. 그림의 왼쪽과 오른쪽 가운데 어디가 밝은지로 짐작한다.
    static func side(of drawn: CGImage) -> CGFloat {
        guard let ctx = makeContext(3, 2) else { return 0.01 }
        ctx.interpolationQuality = .medium
        ctx.draw(drawn, in: CGRect(x: 0, y: 0, width: 3, height: 2))
        guard let px = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return 0.01 }
        func bright(_ x: Int) -> CGFloat { (0..<2).reduce(0) { sum, y in (0..<3).reduce(sum) { $0 + CGFloat(px[y * ctx.bytesPerRow + x * 4 + $1]) } } / 1530 }
        let side = min(1, max(-1, (bright(2) - bright(0)) * 4))
        return side == 0 ? 0.01 : side
    }

    /// 새 장소의 빛에 맞게 상품의 밝기를 조금 바꾸는 배수. 색은 반만 따라가게 해서 상품의 색이 변하지 않게 한다.
    /// `cover`는 상품인 곳이 흰 그림이다. 상품 틈으로 보이는 배경까지 세면 상품의 색이 탁해진다.
    static func light(from before: CGImage, to after: CGImage, on cover: CGImage) -> [CGFloat]? {
        guard let inside = pixels(cover, like: cover) else { return nil }
        func mean(_ image: CGImage) -> [CGFloat]? {
            guard let px = pixels(image, like: cover) else { return nil }
            var sum = [0.0, 0.0, 0.0], count = 0.0
            for i in stride(from: 0, to: px.count, by: 4) where inside[i + 1] > 250 { for c in 0..<3 { sum[c] += Double(px[i + 2 - c]) }; count += 1 }
            return count > 0 ? sum.map { CGFloat($0 / count) } : nil
        }
        guard let old = mean(before), let new = mean(after) else { return nil }
        // 상품에 거의 없는 색은 조금만 달라져도 배수가 크게 변한다. 그래서 밝기는 눈에 보이는 밝기로 견주고, 색은 상품에 있는 만큼만 따라간다.
        func seen(_ color: [CGFloat]) -> CGFloat { max(1, color[0] * 0.3 + color[1] * 0.59 + color[2] * 0.11) }
        let change = seen(new) / seen(old), bright = min(1.08, max(0.94, change)), most = max(1, old.max() ?? 1)
        return (0..<3).map { bright * (1 + (min(1.1, max(0.9, new[$0] / max(1, old[$0]) / change)) - 1) * 0.5 * old[$0] / most) }
    }
}
