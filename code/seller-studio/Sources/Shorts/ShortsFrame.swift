import AppKit

extension ShortsRenderer {
    // MARK: 프레임 그리기

    private static func ease(_ t: Double) -> CGFloat { CGFloat(1 - pow(1 - min(1, max(0, t)), 3)) }
    /// 살짝 지나쳤다가 돌아오는 움직임.
    private static func spring(_ t: Double) -> CGFloat {
        let x = min(1, max(0, t)) - 1, c = 1.9
        return CGFloat(1 + (c + 1) * x * x * x + c * x * x)
    }
    private static func flip(_ r: CGRect) -> CGRect { CGRect(x: r.minX, y: H - r.maxY, width: r.width, height: r.height) }

    private static func drawScene(_ s: Scene, at local: Double, look: Look, in ctx: CGContext, first: Bool = false) {
        let screen = CGRect(x: 0, y: 0, width: W, height: H)
        ctx.setFillColor(s.background.cg)
        ctx.fill(screen)
        if s.veil == nil { decorate(s, at: local, look: look, in: ctx) }

        if let footage = s.footage {
            let frame = flip(s.frame), size = footage.size, p = CGFloat(min(1, max(0, local / (s.duration + transition))))
            // 동영상은 스스로 움직이므로 다가가지 않는다.
            let zoom = max(frame.width / size.width, frame.height / size.height) * (footage.moves && !footage.calm ? 1 : 1 + (s.push > 0 ? p : p - 1) * s.push)
            let place = CGRect(x: frame.midX - size.width * zoom / 2, y: frame.midY - size.height * zoom / 2, width: size.width * zoom, height: size.height * zoom)
            ctx.saveGState()
            switch s.mask {
            case .none: ctx.clip(to: frame)
            case .rounded(let radius):
                ctx.addPath(CGPath(roundedRect: frame, cornerWidth: radius, cornerHeight: radius, transform: nil))
                ctx.clip()
            case .circle:
                ctx.addEllipse(in: frame)
                ctx.clip()
            case .slant:
                ctx.addLines(between: [CGPoint(x: 0, y: H), CGPoint(x: W, y: H), CGPoint(x: W, y: frame.minY + 110), CGPoint(x: 0, y: frame.minY)])
                ctx.clip()
            }
            ctx.interpolationQuality = .medium
            let look = footage.look(at: local, of: s.duration)
            // 동영상은 32의 배수로 맞추느라 비율이 조금 다르다. 늘이지 않고 자리를 채운다.
            let fill = max(place.width / CGFloat(look.now.width), place.height / CGFloat(look.now.height))
            let w = CGFloat(look.now.width) * fill, h = CGFloat(look.now.height) * fill
            let whole = CGRect(x: place.midX - w / 2, y: place.midY - h / 2, width: w, height: h)
            if s.drop > 0 {
                // 머리 위 빈 배경만 위아래로 늘이고, 그 아래는 그대로 내린다.
                let edge = H - s.clear - s.drop, scale = (s.clear + s.drop) / s.clear
                ctx.saveGState()
                ctx.clip(to: CGRect(x: 0, y: edge, width: W, height: H - edge))
                ctx.draw(look.now, in: CGRect(x: whole.minX, y: H - (H - whole.minY) * scale, width: w, height: h * scale))
                ctx.restoreGState()
                ctx.clip(to: CGRect(x: 0, y: 0, width: W, height: edge))
            }
            ctx.draw(look.now, in: whole.offsetBy(dx: 0, dy: -s.drop))
            if let next = look.next {
                ctx.setAlpha(look.mix)
                ctx.draw(next, in: place)
            }
            ctx.restoreGState()
        }
        if let veil = s.veil {
            let c: CGFloat = veil.light ? 1 : 0, reach = veil.solid.map { min(H, $0 + 320) } ?? H * (veil.bottom ? 0.56 : 0.44)
            let colors = [veil.strength, veil.strength * (veil.solid == nil ? 0.75 : 1), 0].map { CGColor(srgbRed: c, green: c, blue: c, alpha: $0) }
            if let shade = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: [0, veil.solid.map { $0 / reach } ?? 0.6, 1]) {
                ctx.drawLinearGradient(shade, start: CGPoint(x: 0, y: veil.bottom ? 0 : H), end: CGPoint(x: 0, y: veil.bottom ? reach : H - reach), options: [])
            }
        }
        for (i, ribbon) in s.ribbons.enumerated() { band(ribbon.0, fill: ribbon.1, y: i == 0 ? 400 : 1420, angle: i == 0 ? -5 : 4, shift: CGFloat(local) * (i == 0 ? -190 : 190), in: ctx) }
        for piece in s.pieces { draw(piece, at: first ? local + 1 : local, look: look, in: ctx) }
    }

    /// 단색 바탕이 심심하지 않게 글씨 느낌에 맞는 무늬를 움직인다.
    private static func decorate(_ s: Scene, at t: Double, look: Look, in ctx: CGContext) {
        let tint = s.background.mixed(s.background.textColor, 0.09)
        ctx.saveGState()
        defer { ctx.restoreGState() }
        switch look.type {
        case "impact":
            ctx.setFillColor(tint.cg)
            let gap: CGFloat = 260, shift = CGFloat(t * 90).truncatingRemainder(dividingBy: gap)
            var x = -H * 0.5 - gap + shift
            while x < W { ctx.addLines(between: [CGPoint(x: x, y: 0), CGPoint(x: x + 110, y: 0), CGPoint(x: x + 110 + H * 0.4, y: H), CGPoint(x: x + H * 0.4, y: H)]); ctx.closePath(); x += gap }
            ctx.fillPath()
        case "friendly":
            ctx.setFillColor(tint.cg)
            for i in 0..<9 {
                let r = CGFloat(50 + (i * 53) % 130), a = Double(i) * 2.4
                let x = CGFloat((i * 397) % 1080) + CGFloat(sin(t * 0.9 + a)) * 34, y = CGFloat((i * 631) % 1920) + CGFloat(cos(t * 0.7 + a)) * 46
                ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            }
        case "elegant":
            ctx.setStrokeColor(s.background.mixed(s.background.textColor, 0.35).cg)
            ctx.setLineWidth(2)
            // 테두리 선이 그려지듯 나타난다.
            let box = CGRect(x: 44, y: 120, width: W - 88, height: H - 240), long = 2 * (box.width + box.height)
            ctx.setLineDash(phase: 0, lengths: [long * ease(t / 1.4), long])
            ctx.stroke(box)
        default:
            ctx.setStrokeColor(tint.cg)
            ctx.setLineWidth(2)
            let shift = CGFloat(t * 24).truncatingRemainder(dividingBy: 135)
            for i in 0...8 { ctx.move(to: CGPoint(x: CGFloat(i) * 135 , y: 0)); ctx.addLine(to: CGPoint(x: CGFloat(i) * 135, y: H)) }
            for i in 0...15 { ctx.move(to: CGPoint(x: 0, y: CGFloat(i) * 135 - shift)); ctx.addLine(to: CGPoint(x: W, y: CGFloat(i) * 135 - shift)) }
            ctx.strokePath()
        }
    }

    private static func turn(_ ctx: CGContext, around c: CGPoint, degrees: CGFloat, scale: CGFloat = 1) {
        ctx.translateBy(x: c.x, y: c.y)
        ctx.rotate(by: degrees * .pi / 180)
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: -c.x, y: -c.y)
    }

    private static func band(_ text: CGImage, fill: RGB, y: CGFloat, angle: CGFloat, shift: CGFloat, in ctx: CGContext) {
        let w = CGFloat(text.width) / 2, h = CGFloat(text.height) / 2, cy = H - y
        ctx.saveGState()
        turn(ctx, around: CGPoint(x: W / 2, y: cy), degrees: angle)
        ctx.setFillColor(fill.cg)
        ctx.fill(CGRect(x: -200, y: cy - h / 2 - 20, width: W + 400, height: h + 40))
        ctx.draw(text, in: CGRect(x: (W - w) / 2 + shift, y: cy - h / 2, width: w, height: h))
        ctx.restoreGState()
    }

    private static func draw(_ piece: Piece, at local: Double, look: Look, in ctx: CGContext) {
        let t = (local - 0.10 - piece.delay) / (look.motion == "smooth" ? 0.55 : 0.36)
        guard t > 0 else { return }
        let frame = flip(piece.frame), p = ease(t)
        ctx.saveGState()
        ctx.setAlpha(min(1, CGFloat(t) * 2.2))
        var angle = piece.angle, scale: CGFloat = 1
        switch look.motion {
        case "smooth": ctx.translateBy(x: 0, y: -(1 - p) * 46)
        case "playful":
            ctx.translateBy(x: 0, y: (1 - spring(t)) * 90)
            angle += (1 - spring(t)) * 14
        default: scale = 0.55 + 0.45 * spring(t)
        }
        turn(ctx, around: CGPoint(x: frame.midX, y: frame.midY), degrees: angle, scale: scale)
        ctx.interpolationQuality = .medium
        ctx.draw(piece.image, in: frame)
        ctx.restoreGState()
    }

    static func drawFrame(_ time: Double, scenes: [Scene], look: Look, in ctx: CGContext) {
        let i = scenes.lastIndex { $0.start <= time } ?? 0
        let now = scenes[i], local = time - now.start
        // 사람이 있던 장면에서 넘어갈 때 겹치면 얼굴이 다음 그림에 비친다.
        guard i > 0, local < transition, now.cut != .none, scenes[i - 1].footage?.hasPeople != true else { return drawScene(now, at: local, look: look, in: ctx, first: i == 0) }
        let old = scenes[i - 1]
        drawScene(old, at: old.duration + local, look: look, in: ctx, first: i == 1)
        ctx.saveGState()
        ctx.setAlpha(ease(local / transition))
        ctx.beginTransparencyLayer(in: CGRect(x: 0, y: 0, width: W, height: H), auxiliaryInfo: nil)
        drawScene(now, at: local, look: look, in: ctx)
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }
}
