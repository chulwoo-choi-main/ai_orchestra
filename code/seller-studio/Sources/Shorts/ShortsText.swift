import AppKit

extension ShortsRenderer {
    // MARK: 글자

    private static func attributes(_ look: Look, size: CGFloat, color: RGB, shadow: Bool = false) -> [NSAttributedString.Key: Any] {
        var a: [NSAttributedString.Key: Any] = [
            .font: NSFont(name: look.font, size: size) ?? .systemFont(ofSize: size, weight: .heavy), .foregroundColor: color.ns, .kern: -size * 0.025,
        ]
        if shadow {
            let s = NSShadow()
            s.shadowColor = (color.luminance > 0.5 ? NSColor.black : .white).withAlphaComponent(0.45)
            s.shadowBlurRadius = 22
            a[.shadow] = s
        }
        return a
    }

    /// 글자를 두 배 크기로 그려 커질 때도 또렷하게 한다. `pad`는 글자 둘레의 여백.
    private static func picture(_ string: NSAttributedString, pad: CGSize, fill: RGB? = nil, radius: CGFloat = 0) -> CGImage {
        let size = string.size()
        let w = ceil(size.width) + pad.width * 2, h = ceil(size.height) + pad.height * 2
        let ctx = makeContext(Int(w * 2), Int(h * 2))!
        ctx.scaleBy(x: 2, y: 2)
        if let fill {
            ctx.setFillColor(fill.cg)
            ctx.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: w, height: h), cornerWidth: min(radius, h / 2), cornerHeight: min(radius, h / 2), transform: nil))
            ctx.fillPath()
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        string.draw(at: CGPoint(x: pad.width, y: pad.height))
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage()!
    }

    static func label(_ text: String, look: Look, fill: RGB, size: CGFloat) -> CGImage {
        var s = size
        while s > 24, NSAttributedString(string: text, attributes: attributes(look, size: s, color: .ink)).size().width > textWidth - s { s *= 0.92 }
        return picture(NSAttributedString(string: text, attributes: attributes(look, size: s, color: fill.textColor)), pad: CGSize(width: s * 0.5, height: s * 0.2), fill: fill, radius: look.radius)
    }

    static func plain(_ text: String, look: Look, width: CGFloat, size: CGFloat, color: RGB, simple: Bool = false, shadow: Bool = false) -> CGImage {
        var s = size
        func make() -> NSAttributedString {
            var a = attributes(look, size: s, color: color, shadow: shadow)
            if simple { a[.font] = NSFont.systemFont(ofSize: s, weight: .medium) }
            return NSAttributedString(string: text, attributes: a)
        }
        while s > 20, make().size().width > width { s *= 0.94 }
        return picture(make(), pad: CGSize(width: 4, height: 2))
    }

    /// `*강조*`를 표시한 낱말로 나눈다.
    private static func words(_ text: String) -> [(text: String, strong: Bool)] {
        // 짧은 강조는 한 덩어리로 묶는다.
        let joined = text.matches(of: #/\*([^*]+)\*/#).allSatisfy { $0.output.1.count <= 9 }
        var out: [(String, Bool)] = [], word = "", on = false, strong = false
        func flush() { if !word.isEmpty { out.append((word, strong)) }; word = ""; strong = on }
        for c in text {
            if c == "*" { on.toggle(); if on { strong = true } } else if c.isWhitespace, !(on && joined) { flush() } else { word.append(c) }
        }
        flush()
        return out
    }

    /// 칸에 맞는 크기를 찾아 줄을 나눈다. 줄 길이는 서로 비슷하게 맞춘다.
    private static func lines(_ words: [(text: String, strong: Bool)], look: Look, width: CGFloat, height: CGFloat, size: CGFloat) -> (lines: [[Int]], widths: [CGFloat], size: CGFloat, step: CGFloat) {
        var size = size
        while true {
            let widths = words.map { NSAttributedString(string: $0.text, attributes: attributes(look, size: size, color: .ink)).size().width }
            let space = size * 0.24, step = size * 1.24
            func wrap(_ limit: CGFloat) -> [[Int]] {
                var rows: [[Int]] = [[]], x: CGFloat = 0
                for (i, w) in widths.enumerated() {
                    if x > 0, x + w > limit { rows.append([]); x = 0 }
                    rows[rows.count - 1].append(i)
                    x += w + space
                }
                return rows
            }
            let rows = wrap(width), widest = widths.max() ?? 0
            if (CGFloat(rows.count) * step <= height && widest <= width) || size < 34 {
                var limit = width
                while limit - 16 > widest, wrap(limit - 16).count == rows.count { limit -= 16 }
                return (wrap(limit), widths, size, step)
            }
            size *= 0.95
        }
    }

    static func layoutWords(_ caption: String, look: Look, width: CGFloat, height: CGFloat, size: CGFloat, color: RGB, mark: RGB, on bg: RGB, shadow: Bool, center: Bool)
        -> (pieces: [Piece], height: CGFloat) {
        let words = words(caption), fit = lines(words, look: look, width: width - size * 0.2, height: height, size: size)
        let s = fit.size, space = s * 0.24, stagger = look.motion == "smooth" ? 0.10 : 0.07
        var pieces: [Piece] = [], n = 0
        for (row, ids) in fit.lines.enumerated() {
            let total = ids.reduce(0) { $0 + fit.widths[$1] } + space * CGFloat(max(0, ids.count - 1))
            var x = center ? (width - total) / 2 : 0
            for i in ids {
                // 사진 위에서는 강조색만으로 잘 안 보이므로 늘 상자를 깐다.
                let boxed = words[i].strong && (look.boxed || shadow)
                let tint = boxed ? mark.textColor : words[i].strong ? mark.readable(on: bg) : color
                let string = NSAttributedString(string: words[i].text, attributes: attributes(look, size: s, color: tint, shadow: shadow && !boxed))
                let pad = boxed ? CGSize(width: s * 0.10, height: 0) : CGSize(width: 24, height: 24)
                let image = picture(string, pad: pad, fill: boxed ? mark : nil, radius: min(look.radius, s * 0.22))
                pieces.append(Piece(image: image, frame: CGRect(x: x - pad.width, y: CGFloat(row) * fit.step - pad.height, width: CGFloat(image.width) / 2, height: CGFloat(image.height) / 2),
                                    delay: Double(n) * stagger, angle: boxed && look.motion == "playful" ? -2.5 : 0))
                x += fit.widths[i] + space
                n += 1
            }
        }
        return (pieces, CGFloat(fit.lines.count) * fit.step)
    }

    /// 줄마다 색이 다른 스티커로 붙인다.
    static func stickers(_ caption: String, look: Look, bottom: CGFloat) -> [Piece] {
        let words = words(caption), fit = lines(words, look: look, width: textWidth - 110, height: 420, size: 112)
        let fills = [look.accent, look.pop, .white], step = fit.step * 1.22
        let top = bottom - CGFloat(fit.lines.count) * step
        return fit.lines.enumerated().map { row, ids in
            let fill = ids.contains { words[$0].strong } ? look.pop : fills[row % 2 == 0 ? 0 : 2]
            let string = NSAttributedString(string: ids.map { words[$0].text }.joined(separator: " "), attributes: attributes(look, size: fit.size, color: fill.textColor))
            let image = picture(string, pad: CGSize(width: fit.size * 0.34, height: fit.size * 0.10), fill: fill, radius: look.radius)
            return Piece(image: image, frame: CGRect(x: textX + (row % 2 == 0 ? 0 : 34), y: top + CGFloat(row) * step, width: CGFloat(image.width) / 2, height: CGFloat(image.height) / 2),
                         delay: Double(row) * 0.22, angle: look.type == "elegant" || look.type == "modern" ? 0 : row % 2 == 0 ? 2.6 : -2.2)
        }
    }
}
