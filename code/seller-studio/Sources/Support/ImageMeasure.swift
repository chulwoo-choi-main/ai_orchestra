import CoreGraphics

/// 사진의 밝기와 색 재기.
extension CGImage {
    /// 평균 밝기(0~1).
    var brightness: Double {
        guard let ctx = makeContext(8, 8) else { return 0.5 }
        ctx.interpolationQuality = .high
        ctx.draw(self, in: CGRect(x: 0, y: 0, width: 8, height: 8))
        guard let raw = ctx.data else { return 0.5 }
        let px = raw.assumingMemoryBound(to: UInt8.self)
        var sum = 0.0
        for y in 0..<8 { for x in 0..<8 { let p = px + y * ctx.bytesPerRow + x * 4; sum += Double(p[0]) + Double(p[1]) + Double(p[2]) } }
        return sum / (64 * 3 * 255)
    }

    /// 어두운 쪽 4%와 밝은 쪽 4% 자리의 밝기(0~1). 평균에 묻히는 가는 끈이나 창문을 찾는다.
    var tones: (dark: Double, light: Double) {
        guard let ctx = makeContext(64, 64) else { return (0.5, 0.5) }
        ctx.interpolationQuality = .high
        ctx.draw(self, in: CGRect(x: 0, y: 0, width: 64, height: 64))
        guard let raw = ctx.data else { return (0.5, 0.5) }
        let px = raw.assumingMemoryBound(to: UInt8.self)
        let all = (0..<64 * 64).map { i -> Double in
            let p = px + i / 64 * ctx.bytesPerRow + i % 64 * 4
            return (0.0722 * Double(p[0]) + 0.7152 * Double(p[1]) + 0.2126 * Double(p[2])) / 255
        }.sorted()
        return (all[all.count * 4 / 100], all[all.count * 96 / 100])
    }

    /// 위나 아래 가장자리의 평균 색.
    func edgeColor(top: Bool) -> RGB {
        let band = max(1, height * 6 / 100)
        guard let strip = cropping(to: CGRect(x: 0, y: top ? 0 : height - band, width: width, height: band)),
              let ctx = makeContext(8, 1) else { return .ink }
        ctx.interpolationQuality = .high
        ctx.draw(strip, in: CGRect(x: 0, y: 0, width: 8, height: 1))
        guard let raw = ctx.data else { return .ink }
        let px = raw.assumingMemoryBound(to: UInt8.self)
        func mean(_ c: Int) -> Double { (0..<8).reduce(0) { $0 + Double(px[$1 * 4 + c]) } / (8 * 255) }
        return RGB(r: mean(2), g: mean(1), b: mean(0))
    }
}
