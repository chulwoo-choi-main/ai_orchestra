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

        if let photo = s.photo {
            let p = CGFloat(min(1, max(0, local / (s.duration + transition))))
            let frame = flip(s.frame)
            // 화면을 채운 사진은 처음에 빠르게 다가와 눈길을 끈다.
            let punch = look.motion == "smooth" ? 0 : (1 - ease(local / 0.5)) * 0.14
            let cover = max(frame.width / CGFloat(photo.width), frame.height / CGFloat(photo.height))
            let zoom = cover * (s.zoom.from + (s.zoom.to - s.zoom.from) * p + punch)
            let w = CGFloat(photo.width) * zoom, h = CGFloat(photo.height) * zoom
            let fx = s.focus.from.x + (s.focus.to.x - s.focus.from.x) * p, fy = s.focus.from.y + (s.focus.to.y - s.focus.from.y) * p
            // 사진이 자리를 항상 꽉 채우게 한다.
            let x = min(frame.minX, max(frame.maxX - w, frame.midX - w * fx)), y = min(frame.minY, max(frame.maxY - h, frame.midY - h * fy))
            ctx.saveGState()
            switch s.mask {
            case .none: ctx.clip(to: frame)
            case .rounded(let radius, let tilt):
                let sway = tilt == 0 ? 0 : tilt + CGFloat(sin(local * 1.6)) * 0.8
                turn(ctx, around: CGPoint(x: frame.midX, y: frame.midY), degrees: sway)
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
            ctx.draw(photo, in: CGRect(x: x, y: y, width: w, height: h))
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
        let t = piece.still ? 1 : (local - 0.10 - piece.delay) / (look.motion == "smooth" ? 0.55 : 0.36)
        guard t > 0 else { return }
        let frame = flip(piece.frame), p = ease(t)
        ctx.saveGState()
        ctx.setAlpha(min(1, CGFloat(t) * 2.2) * (piece.still ? 0.85 : 1))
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
        let now = scenes[i], local = time - now.start, screen = CGRect(x: 0, y: 0, width: W, height: H)
        guard i > 0, local < transition, now.cut != .none else { return drawScene(now, at: local, look: look, in: ctx, first: i == 0) }
        let old = scenes[i - 1], t = local / transition, p = ease(t)
        func before() { drawScene(old, at: old.duration + local, look: look, in: ctx, first: i == 1) }
        func after() { drawScene(now, at: local, look: look, in: ctx) }
        func moved(_ x: CGFloat, _ y: CGFloat, _ body: () -> Void) {
            ctx.saveGState()
            ctx.translateBy(x: x, y: y)
            ctx.clip(to: screen)
            body()
            ctx.restoreGState()
        }
        func faded(_ alpha: CGFloat, _ body: () -> Void) {
            ctx.saveGState()
            ctx.setAlpha(alpha)
            ctx.beginTransparencyLayer(in: screen, auxiliaryInfo: nil)
            body()
            ctx.endTransparencyLayer()
            ctx.restoreGState()
        }
        switch now.cut {
        case .none: break
        case .up:
            moved(0, H * p, before)
            moved(0, -H * (1 - p), after)
        case .left:
            moved(-W * p, 0, before)
            moved(W * (1 - p), 0, after)
        case .fade:
            before()
            faded(p, after)
        case .zoom:
            ctx.saveGState()
            turn(ctx, around: CGPoint(x: W / 2, y: H / 2), degrees: 0, scale: 1 + p * 0.5)
            before()
            ctx.restoreGState()
            faded(min(1, CGFloat(t) * 1.8), after)
        case .iris:
            before()
            let r = p * hypot(W, H) / 2 + 1
            ctx.saveGState()
            ctx.addEllipse(in: CGRect(x: W / 2 - r, y: H / 2 - r, width: r * 2, height: r * 2))
            ctx.clip()
            after()
            ctx.restoreGState()
        case .wipe:
            // 강조색 띠가 지나가면서 장면이 바뀐다.
            before()
            let lean: CGFloat = 260, span = W + lean * 2 + 420, x = -lean - 420 + span * CGFloat(min(1, t))
            ctx.saveGState()
            ctx.addLines(between: [CGPoint(x: -lean * 3, y: 0), CGPoint(x: x, y: 0), CGPoint(x: x + lean, y: H), CGPoint(x: -lean * 3, y: H)])
            ctx.clip()
            after()
            ctx.restoreGState()
            for (n, color) in [look.accent, look.pop].enumerated() {
                let a = x + CGFloat(n) * 210
                ctx.setFillColor(color.cg)
                ctx.addLines(between: [CGPoint(x: a, y: 0), CGPoint(x: a + 212, y: 0), CGPoint(x: a + 212 + lean, y: H), CGPoint(x: a + lean, y: H)])
                ctx.fillPath()
            }
        }
    }
}
