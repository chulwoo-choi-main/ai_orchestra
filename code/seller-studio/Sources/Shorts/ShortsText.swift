import AppKit

extension ShortsRenderer {
    // MARK: 글자

    private static func attributes(_ look: Look, size: CGFloat, color: RGB, shadow: Bool = false) -> [NSAttributedString.Key: Any] {
        var a: [NSAttributedString.Key: Any] = [
            .font: look.font(size), .foregroundColor: color.ns, .kern: -size * 0.025,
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

    static func plain(_ text: String, look: Look, width: CGFloat, size: CGFloat, color: RGB, shadow: Bool = false) -> CGImage {
        var s = size
        func make() -> NSAttributedString { NSAttributedString(string: text, attributes: attributes(look, size: s, color: color, shadow: shadow)) }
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

    /// 줄이 바뀌면 뜻이 끊기는 두 낱말인지. "한 번", "이 가방", "먹을 수"처럼 붙여 읽는 말이다.
    private static func sticks(_ word: String, _ next: String) -> Bool {
        let last = word.split(whereSeparator: \.isWhitespace).last.map(String.init) ?? word, first = next.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? next
        return last.wholeMatch(of: #/한|두|세|네|한두|두세|서너|다섯|여섯|일곱|여덟|아홉|열|첫|몇|매|이|그|저|새|안|못/#) != nil
            || (last.wholeMatch(of: #/[0-9][0-9,.~]*/#) != nil && first.contains(#/^[가-힣A-Za-z%]/#))
            || first.wholeMatch(of: #/(?:수|때|것|뿐|줄|적|만큼)(?:가|이|도|는|은|를|을|만|마다|까지|에|에는)?[,.?!]*/#) != nil
    }

    /// 낱말의 폭으로 줄을 나눈다. 줄 수는 가장 적게 하고, 그 안에서 줄 길이를 비슷하게 맞추되 쉼표 뒤에서 먼저 바꾼다.
    static func rows(_ words: [String], widths: [CGFloat], space: CGFloat, width: CGFloat) -> [[Int]] {
        guard !words.isEmpty else { return [] }
        // best[i]는 i번째 낱말 앞까지 나눈 가장 좋은 방법. 붙여 읽는 말을 끊는 것은 다른 길이 없을 때만 한다.
        var best: [(cuts: Int, rows: Int, cost: CGFloat, from: Int)?] = [(0, 0, 0, 0)]
        for end in 1...words.count {
            var found: (cuts: Int, rows: Int, cost: CGFloat, from: Int)?
            for start in 0..<end {
                let length = widths[start..<end].reduce(0, +) + space * CGFloat(end - start - 1)
                // 칸보다 긴 낱말은 혼자 한 줄에 둔다.
                guard length <= width || end - start == 1, let old = best[start] else { continue }
                let isCut = end < words.count && sticks(words[end - 1], words[end]), pause = end < words.count && words[end - 1].contains(#/[,.?!]$/#)
                let slack = max(0, width - length) / width
                let new = (cuts: old.cuts + (isCut ? 1 : 0), rows: old.rows + 1, cost: old.cost + slack * slack - (pause ? 0.15 : 0), from: start)
                if found.map({ (new.cuts, new.rows, new.cost) < ($0.cuts, $0.rows, $0.cost) }) ?? true { found = new }
            }
            best.append(found)
        }
        var rows: [[Int]] = [], end = words.count
        while end > 0, let step = best[end] { rows.insert(Array(step.from..<end), at: 0); end = step.from }
        return rows
    }

    /// 칸에 맞는 크기를 찾아 줄을 나눈다.
    private static func lines(_ words: [(text: String, strong: Bool)], look: Look, width: CGFloat, height: CGFloat, size: CGFloat) -> (lines: [[Int]], widths: [CGFloat], size: CGFloat, step: CGFloat) {
        var size = size
        while true {
            let widths = words.map { NSAttributedString(string: $0.text, attributes: attributes(look, size: size, color: .ink)).size().width }
            let space = size * 0.24, step = size * 1.24
            let rows = rows(words.map(\.text), widths: widths, space: space, width: width)
            // 붙여 읽는 말이 한 줄에 안 들어가면 글자를 줄인다.
            let isCut = rows.dropLast().contains { sticks(words[$0.last!].text, words[$0.last! + 1].text) }
            if (CGFloat(rows.count) * step <= height && (widths.max() ?? 0) <= width && !isCut) || size < 34 { return (rows, widths, size, step) }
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
    static func stickers(_ caption: String, look: Look, top: CGFloat? = nil, bottom: CGFloat = 0, height: CGFloat = 420) -> [Piece] {
        let words = words(caption), fit = lines(words, look: look, width: textWidth - 110, height: height / 1.22, size: 112)
        let fills = [look.accent, look.pop, .white], step = fit.step * 1.22
        let top = top ?? bottom - CGFloat(fit.lines.count) * step
        return fit.lines.enumerated().map { row, ids in
            let fill = ids.contains { words[$0].strong } ? look.pop : fills[row % 2 == 0 ? 0 : 2]
            let string = NSAttributedString(string: ids.map { words[$0].text }.joined(separator: " "), attributes: attributes(look, size: fit.size, color: fill.textColor))
            let image = picture(string, pad: CGSize(width: fit.size * 0.34, height: fit.size * 0.10), fill: fill, radius: look.radius)
            return Piece(image: image, frame: CGRect(x: textX + (row % 2 == 0 ? 0 : 34), y: top + CGFloat(row) * step, width: CGFloat(image.width) / 2, height: CGFloat(image.height) / 2),
                         delay: Double(row) * 0.22, angle: look.type == "elegant" || look.type == "modern" ? 0 : row % 2 == 0 ? 2.6 : -2.2)
        }
    }
}
