import AppKit
import CoreImage
import Vision

/// 상품 사진에 화살표와 치수를 붙인 그림. 숫자는 판매자가 적은 것만 쓰고, 이미지 모델이 아니라 프로그램이 쓴다.
enum SizeChart {
    struct Measure { let name: String; let value: String; let mm: Double? }

    /// 배경을 지운 상품. `rows`는 위에서 아래로 100줄로 나눠 줄마다 상품이 차지하는 폭의 비율이다.
    private struct Cutout { let image: CGImage; let rows: [Double] }

    /// 항목을 그림에 그릴 치수와 아래에 따로 적을 항목으로 나눈다.
    static func split(_ items: [String]) -> (width: Measure?, height: Measure?, depth: Measure?, rest: [String]) {
        var found: [(Measure, String)] = [], rest: [String] = []
        for item in items {
            let parts = item.split(separator: ":", maxSplits: 1).map { String($0).trimmed }
            // "크기: 가로 38cm × 세로 34cm"처럼 한 항목에 여러 치수를 적기도 한다.
            let pieces = (parts.last ?? "").split(whereSeparator: { "×xX*,".contains($0) }).map { measure(String($0)) }
            if parts.count == 2, let one = measure(parts[0] + " " + parts[1]) { found.append((one, item)) }
            else if !pieces.isEmpty, pieces.allSatisfy({ $0 != nil }) { found += pieces.map { ($0!, "\($0!.name): \($0!.value)") } }
            else { rest.append(item) }
        }
        func take(_ names: [String]) -> Measure? {
            for name in names { if let i = found.firstIndex(where: { $0.0.name == name }) { return found.remove(at: i).0 } }
            return nil
        }
        // 침대처럼 세로와 높이를 모두 적었으면 세로는 앞뒤 길이다.
        let flat = found.contains { $0.0.name == "높이" } && found.contains { $0.0.name == "세로" }
        let width = take(["가로", "너비", "지름", "폭"]), height = take(flat ? ["높이"] : ["높이", "세로"]), depth = take(flat ? ["세로"] : ["깊이", "바닥 폭", "두께"])
        return (width, height, depth, found.map(\.1) + rest)
    }

    private static func measure(_ text: String) -> Measure? {
        guard let m = text.trimmed.firstMatch(of: #/^(?:전체 |제품 |상품 )?(가로|세로|높이|너비|폭|지름|깊이|두께|바닥 ?폭)\s*((?:약 ?)?([0-9][0-9.,]*)\s?(cm|mm|m|인치|센티미터|센티|밀리미터|미터))$/#) else { return nil }
        let unit: Double? = switch m.output.4 { case "cm", "센티", "센티미터": 10; case "mm", "밀리미터": 1; case "m", "미터": 1000; default: 25.4 }
        let name = String(m.output.1) == "바닥폭" ? "바닥 폭" : String(m.output.1)
        return Measure(name: name, value: String(m.output.2), mm: Double(m.output.3.replacingOccurrences(of: ",", with: "")).flatMap { n in unit.map { n * $0 } })
    }

    /// 치수 그림. 상품만 깨끗이 떼어 낼 수 없거나 적은 치수와 사진의 비율이 다르면 nil. 틀린 자리에 화살표를 긋지 않는다.
    static func html(_ photo: CGImage, items: [String], inner: Int, source: (CGImage) -> String, text: (String) -> String) -> (chart: String, rest: [String])? {
        let size = split(items)
        guard size.width != nil || size.height != nil, let cut = cutout(photo) else { return nil }
        let ratio = Double(cut.image.height) / Double(cut.image.width)
        // 위쪽에 손잡이나 끈만 있는 부분. 가방의 세로는 보통 손잡이를 뺀 길이다.
        let handle = Double(cut.rows.firstIndex { $0 > 0.6 } ?? 0) / Double(cut.rows.count)
        var top = 0.0, rest = size.rest, height = size.height
        if let w = size.width?.mm, let h = height?.mm, w > 0 {
            let part = h / w / ratio
            if part < 0.85, handle > 0.12, abs((1 - part) - handle) < 0.12 { top = handle } else if abs(part - 1) > 0.18 { return nil }
        } else if Double(cut.rows.firstIndex { $0 > 0.32 } ?? 0) / Double(cut.rows.count) > 0.2, let h = height {
            // 손잡이까지 잰 길이인지 알 수 없다.
            rest.insert("\(h.name): \(h.value)", at: 0)
            height = nil
        }
        guard size.width != nil || height != nil else { return nil }
        let side = 175.0, w = min(Double(inner) - side * 2, 660 / ratio), h = w * ratio, left = (Double(inner) - w) / 2
        func n(_ v: Double) -> String { String(format: "%.1f", v) }
        func label(_ m: Measure, _ style: String) -> String { "<p style=\"\(style)\"><small>\(text(m.name))</small>\(text(m.value))</p>" }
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
        if let m = height {
            lines += line(left - 30, h * top, left - 30, h)
            labels += label(m, "left:0;width:\(n(left - 48))px;top:\(n(h * (1 + top) / 2 - 46))px;text-align:right")
        }
        if let m = size.depth {
            lines += line(left + w + 16, h, left + w + 66, h - 50)
            labels += label(m, "left:\(n(left + w + 72))px;width:\(n(left - 72 + 40))px;top:\(n(h - 30))px;text-align:left")
        }
        let total = h + (size.width == nil ? 10 : 140)
        return ("<div class=\"chart\" style=\"height:\(n(total))px\"><img alt=\"\" style=\"left:\(n(left))px;width:\(n(w))px;height:\(n(h))px\" src=\"\(source(cut.image))\"><svg width=\"\(inner)\" height=\"\(n(total))\">\(lines)</svg>\(labels)</div>", rest)
    }

    /// 사진에서 상품만 떼어 흰 바탕에 놓는다. 흰 배경이 아닌데 다른 물건이 함께 있거나 상품이 잘렸으면 nil.
    private static func cutout(_ photo: CGImage) -> Cutout? {
        let request = VNGenerateForegroundInstanceMaskRequest(), handler = VNImageRequestHandler(cgImage: photo)
        guard (try? handler.perform([request])) != nil, let found = request.results?.first, found.allInstances.count == 1 || plain(photo),
              let buffer = try? found.generateMaskedImage(ofInstances: found.allInstances, from: handler, croppedToInstancesExtent: true) else { return nil }
        let shape = CIImage(cvPixelBuffer: buffer)
        guard let cut = CIContext().createCGImage(shape, from: shape.extent), cut.width > photo.width / 8, cut.height > photo.height / 8,
              cut.width < photo.width * 98 / 100, cut.height < photo.height * 98 / 100 else { return nil }
        var alpha = [UInt8](repeating: 0, count: 10_000)
        guard let small = CGContext(data: &alpha, width: 100, height: 100, bitsPerComponent: 8, bytesPerRow: 100, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue),
              let flat = CGContext(data: nil, width: cut.width, height: cut.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        small.draw(cut, in: CGRect(x: 0, y: 0, width: 100, height: 100))
        let all = CGRect(x: 0, y: 0, width: cut.width, height: cut.height)
        flat.setFillColor(.white)
        flat.fill(all)
        flat.draw(cut, in: all)
        let rows = (0..<100).map { y in Double(alpha[(y * 100)..<(y * 100 + 100)].filter { $0 > 127 }.count) / 100 }
        return flat.makeImage().map { Cutout(image: $0, rows: rows) }
    }

    /// 네 귀퉁이가 모두 밝고 비슷한 색인지 본다.
    private static func plain(_ photo: CGImage) -> Bool {
        var px = [UInt8](repeating: 0, count: 20 * 20 * 4)
        guard let ctx = CGContext(data: &px, width: 20, height: 20, bitsPerComponent: 8, bytesPerRow: 80, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
        ctx.draw(photo, in: CGRect(x: 0, y: 0, width: 20, height: 20))
        let corners = [0, 19, 380, 399].map { i in (0..<3).map { Int(px[i * 4 + $0]) } }
        return corners.allSatisfy { $0.min()! > 190 } && (0..<3).allSatisfy { c in corners.map { $0[c] }.max()! - corners.map { $0[c] }.min()! < 40 }
    }
}
