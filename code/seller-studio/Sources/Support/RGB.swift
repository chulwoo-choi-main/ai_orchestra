import AppKit

// MARK: - 색

struct RGB {
    var r: Double, g: Double, b: Double

    init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }

    var saturation: Double { let top = max(r, g, b); return top > 0 ? (top - min(r, g, b)) / top : 0 }

    /// 색상환 각도(0~360). 회색에 가까우면 없다.
    var hue: Double? {
        let top = max(r, g, b), range = top - min(r, g, b)
        guard top > 0, range / top > 0.2 else { return nil }
        let h = top == r ? (g - b) / range : top == g ? (b - r) / range + 2 : (r - g) / range + 4
        return (h * 60 + 360).truncatingRemainder(dividingBy: 360)
    }

    /// 영어로 부르는 큰 색 이름. 갈색, 베이지처럼 한 낱말로 부르기 애매한 계열은 없다.
    var family: String? {
        guard let hue else { return nil }
        return switch hue { case 75..<170: "green"; case 185..<250: "blue"; case 255..<295: "purple"; default: nil }
    }

    init?(hex: String) {
        let text = hex.trimmed.replacingOccurrences(of: "#", with: "")
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        self.init(r: Double(value >> 16 & 255) / 255, g: Double(value >> 8 & 255) / 255, b: Double(value & 255) / 255)
    }

    var hex: String { String(format: "#%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded())) }
    var cg: CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: 1) }
    var ns: NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }

    var luminance: Double {
        func f(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b)
    }

    func contrast(_ other: RGB) -> Double {
        let a = luminance, b = other.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    func mixed(_ other: RGB, _ amount: Double) -> RGB {
        RGB(r: r + (other.r - r) * amount, g: g + (other.g - g) * amount, b: b + (other.b - b) * amount)
    }

    /// 이 색 위에 올릴 글자색. 주황이나 청록처럼 선명한 바탕에서는 먹색보다 흰색이 깨끗해 보이므로, 읽힐 만하면 흰색을 쓴다.
    var textColor: RGB { contrast(.white) >= min(contrast(.ink), saturation > 0.5 ? 3.8 : .infinity) ? .white : .ink }

    /// 초록이나 파랑처럼 흰 글자도 먹색 글자도 또렷하지 않은 중간 밝기의 선명한 색을, 흰 글자가 잘 읽힐 만큼만 짙게 한다.
    var deepened: RGB {
        // 초록은 먹색 글자와의 대비가 숫자로는 높아도 눈에는 탁해 보여, 더 밝은 초록까지 짙게 한다.
        guard saturation > 0.5, ((family == "green" ? 2.3 : 3)..<4.5).contains(contrast(.white)) else { return self }
        var color = self
        for _ in 0..<40 where color.contrast(.white) < 4.5 { color = color.mixed(RGB(r: 0, g: 0, b: 0), 0.03) }
        return color
    }

    /// 바탕 위에서 읽히도록 필요한 만큼 어둡게 하거나 밝게 한다.
    func readable(on background: RGB) -> RGB {
        let target = background.textColor
        var color = self
        for _ in 0..<40 where color.contrast(background) < 4.5 { color = color.mixed(target, 0.12) }
        return color
    }

    static let white = RGB(r: 1, g: 1, b: 1)
    static let ink = RGB(r: 0.09, g: 0.10, b: 0.13)

    /// 사진에서 가장 선명한 색을 고른다. 흑백에 가까우면 짙은 회청색.
    static func dominant(in image: CGImage) -> RGB {
        guard let ctx = makeContext(40, 40) else { return .ink }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: 40, height: 40))
        guard let raw = ctx.data else { return .ink }
        let px = raw.assumingMemoryBound(to: UInt8.self)
        var bins = [(w: Double, r: Double, g: Double, b: Double)](repeating: (0, 0, 0, 0), count: 12)
        for y in 0..<40 {
            for x in 0..<40 {
                let p = px + y * ctx.bytesPerRow + x * 4
                let color = NSColor(srgbRed: CGFloat(p[2]) / 255, green: CGFloat(p[1]) / 255, blue: CGFloat(p[0]) / 255, alpha: 1)
                let s = Double(color.saturationComponent), v = Double(color.brightnessComponent)
                guard s > 0.3, v > 0.2 else { continue }
                let w = s, i = min(11, Int(color.hueComponent * 12))
                bins[i].w += w
                bins[i].r += Double(color.redComponent) * w
                bins[i].g += Double(color.greenComponent) * w
                bins[i].b += Double(color.blueComponent) * w
            }
        }
        guard let best = bins.max(by: { $0.w < $1.w }), best.w > 12 else { return RGB(r: 0.20, g: 0.27, b: 0.36) }
        return RGB(r: best.r / best.w, g: best.g / best.w, b: best.b / best.w)
    }
}
