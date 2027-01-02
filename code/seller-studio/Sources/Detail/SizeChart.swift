import CoreGraphics
import Foundation

/// 상품 사진에 화살표와 치수를 붙인 그림. 숫자는 판매자가 적은 것만 쓰고, 이미지 모델이 아니라 프로그램이 쓴다.
enum SizeChart {
    /// 치수 그림. 사진에 맞는 치수가 없으면 nil.
    static func html(_ photo: CGImage, items: [String], inner: Int, source: (CGImage) -> String, text: (String) -> String) -> (chart: String, rest: [String])? {
        guard let size = SizeMeasure(photo, items: items) else { return nil }
        let ratio = Double(size.cut.image.height) / Double(size.cut.image.width)
        let side = 175.0, w = min(Double(inner) - side * 2, 660 / ratio), h = w * ratio, left = (Double(inner) - w) / 2
        func n(_ v: Double) -> String { String(format: "%.1f", v) }
        func label(_ m: SizeMeasure.Measure, _ style: String) -> String { "<p style=\"\(style)\"><small>\(text(m.name))</small>\(text(m.value))</p>" }
        func line(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> String {
            // 양 끝에 화살촉을 직접 그린다.
            let a = atan2(y2 - y1, x2 - x1)
            func tip(_ x: Double, _ y: Double, _ d: Double) -> String { [d + 0.45, d - 0.45].map { "M\(n(x)) \(n(y))L\(n(x + 15 * cos($0))) \(n(y + 15 * sin($0)))" }.joined() }
            return "<path d=\"M\(n(x1)) \(n(y1))L\(n(x2)) \(n(y2))\(tip(x1, y1, a))\(tip(x2, y2, a + .pi))\"/>"
        }
        var lines = "", labels = ""
        if let m = size.width {
            lines += line(left, h + 34, left + w, h + 34)
            labels += label(m, "left:0;width:\(inner)px;top:\(n(h + 48))px;text-align:center")
        }
        if let m = size.height {
            lines += line(left - 30, h * size.top, left - 30, h)
            labels += label(m, "left:0;width:\(n(left - 48))px;top:\(n(h * (1 + size.top) / 2 - 46))px;text-align:right")
        }
        if let m = size.depth {
            lines += line(left + w + 16, h, left + w + 66, h - 50)
            labels += label(m, "left:\(n(left + w + 72))px;width:\(n(left - 72 + 40))px;top:\(n(h - 30))px;text-align:left")
        }
        let total = h + (size.width == nil ? 10 : 140)
        return ("<div class=\"chart\" style=\"height:\(n(total))px\"><img alt=\"\" style=\"left:\(n(left))px;width:\(n(w))px;height:\(n(h))px\" src=\"\(source(size.cut.image))\"><svg width=\"\(inner)\" height=\"\(n(total))\">\(lines)</svg>\(labels)</div>", size.rest)
    }
}
