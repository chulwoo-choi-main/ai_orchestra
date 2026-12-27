import AppKit
import AVFoundation
import Vision

/// 사진과 문구로 1080x1920 세로 영상을 만든다. 색, 글씨, 배치, 움직임은 상품마다 다르다.
enum ShortsRenderer {
    static let width = 1080, height = 1920, fps = 30
    static let transition = 0.45
    static let W = CGFloat(width), H = CGFloat(height)

    /// 이미지가 들어가는 구성과 알맞은 가로세로 비율.
    static let imageLayouts: [String: CGFloat] = ["full": 0.5625, "bottom": 0.5625, "sticker": 0.5625, "split": 1, "card": 0.8, "circle": 1]
    static let layouts = ["full", "bottom", "sticker", "split", "card", "circle", "type", "band"]

    /// 앱 버튼에 가리지 않는 글자 영역. y는 위에서부터 잰 값.
    static let textX: CGFloat = 80, textWidth: CGFloat = 860, safeTop: CGFloat = 220, safeBottom: CGFloat = 1510

    /// 영상 전체에 쓰는 모양.
    private struct Look {
        let page: RGB, accent: RGB, pop: RGB
        let type: String, shape: String, motion: String
        let seed: Int
        var radius: CGFloat { shape == "sharp" ? 0 : shape == "round" ? 64 : 28 }
        var font: String {
            switch type {
            case "elegant": "AppleMyungjo"
            case "modern": "AppleSDGothicNeo-SemiBold"
            case "friendly": "AppleSDGothicNeo-ExtraBold"
            default: "AppleSDGothicNeo-Heavy"
            }
        }
        /// 강조한 낱말에 색 상자를 까는지, 색만 바꾸는지.
        var boxed: Bool { type == "impact" || type == "friendly" }
    }

    /// 따로 움직이는 글자 조각.
    private struct Piece {
        let image: CGImage
        let frame: CGRect          // 위에서부터 잰 좌표
        let delay: Double
        var angle: CGFloat = 0
        var still = false
    }

    private enum Mask { case none, rounded(CGFloat, tilt: CGFloat), circle, slant }
    private enum Cut: CaseIterable { case up, left, fade, wipe, iris, zoom }

    private struct Scene {
        let start: Double, duration: Double
        let background: RGB
        let photo: CGImage?
        let frame: CGRect          // 사진 자리. 위에서부터 잰 좌표
        let mask: Mask
        let zoom: (from: CGFloat, to: CGFloat)
        let focus: (from: CGPoint, to: CGPoint)
        let veil: (bottom: Bool, light: Bool)?
        let pieces: [Piece]
        let ribbons: [(CGImage, RGB)]
        let cut: Cut
    }

    static func render(copy: ShortsCopy, info: ProductInfo, images: [String: Asset], voice: Bool, music: Bool,
                       to url: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        let voices = try await Audio.speak(copy.scenes.map { voice ? $0.narration : "" })
        progress(0)
        let d = copy.design
        let accent = RGB(hex: d.accent) ?? .ink
        let look = Look(page: RGB(hex: d.background) ?? .white, accent: accent, pop: RGB(hex: d.pop) ?? accent.mixed(.white, 0.7),
                        type: d.type, shape: d.shape, motion: d.motion, seed: copy.productName.unicodeScalars.reduce(0) { $0 + Int($1.value) })
        var scenes: [Scene] = [], tracks: [(at: Double, samples: [Float])] = []
        var time = 0.0
        for (i, scene) in copy.scenes.enumerated() {
            let reading = min(4.2, max(2.2, 1.3 + Double(scene.caption.count) * 0.08))
            let isLast = i == copy.scenes.count - 1
            let duration = max(reading, Double(voices[i].count) / Audio.rate + 0.55) + (isLast ? 1.1 : 0)
            scenes.append(try makeScene(scene, copy: copy, info: info, asset: images["\(i)"], voiced: !voices[i].isEmpty, index: i, isLast: isLast, look: look, start: time, duration: duration))
            tracks.append((time + 0.3, voices[i]))
            time += duration
        }
        let audio = Audio.mix(seconds: time, voices: tracks, music: music, mood: d.type)
        try await write(scenes: scenes, look: look, seconds: time, audio: audio, to: url, progress: progress)
    }

    // MARK: 장면 준비

    private static func makeScene(_ scene: ShortsCopy.Scene, copy: ShortsCopy, info: ProductInfo, asset: Asset?, voiced: Bool, index: Int, isLast: Bool,
                                  look: Look, start: Double, duration: Double) throws -> Scene {
        var layout = scene.layout, pieces: [Piece] = [], ribbons: [(CGImage, RGB)] = [], veil: (Bool, Bool)?
        var photo: CGImage?, frame = CGRect.zero, mask = Mask.none
        let palette = [look.accent, look.page, look.pop]
        var background = palette[(index + look.seed) % 3]
        if layout == "type" || layout == "band" { background = index % 2 == 0 ? look.accent : look.pop }

        func cropped(_ ratio: CGFloat, closest: CGFloat = 1) -> CGImage? {
            guard let image = asset?.image else { return nil }
            return image.cropping(to: productCrop(image, preferred: ratio, closest: closest)) ?? image
        }
        if asset == nil, imageLayouts[layout] != nil { layout = "type" }
        // 화면을 채우면 상품이 잘리는 사진은 카드로 보여 준다.
        if ["full", "bottom", "sticker"].contains(layout), let cut = cropped(W / H, closest: 0.85), abs(CGFloat(cut.width) / CGFloat(cut.height) - W / H) > 0.03 { layout = "card" }
        if isLast { layout = "closing" }

        /// 작은 말과 자막을 위(또는 아래)부터 놓고 차지한 끝 위치를 돌려준다.
        func write(top: CGFloat? = nil, bottom: CGFloat? = nil, middle: CGFloat? = nil, maxHeight: CGFloat, size: CGFloat, on bg: RGB, shadow: Bool = false, center: Bool = false) -> CGFloat {
            let color = bg.textColor
            let mark = shadow ? (look.pop.contrast(bg) > look.accent.contrast(bg) ? look.pop : look.accent) : (bg.contrast(look.accent) > bg.contrast(look.pop) ? look.accent : look.pop)
            let text = layoutWords(scene.caption, look: look, width: textWidth, height: maxHeight, size: size, color: color, mark: mark, on: bg, shadow: shadow, center: center)
            let chip = scene.label.trimmed.isEmpty ? nil : label(scene.label.trimmed, look: look, fill: mark, size: 40)
            let gap: CGFloat = chip == nil ? 0 : 92
            let y = top ?? bottom.map { $0 - text.height - gap } ?? (middle! - (text.height + gap) / 2)
            if let chip {
                let w = CGFloat(chip.width) / 2, h = CGFloat(chip.height) / 2
                pieces.append(Piece(image: chip, frame: CGRect(x: center ? textX + (textWidth - w) / 2 : textX, y: y, width: w, height: h), delay: 0))
            }
            pieces += text.pieces.map { Piece(image: $0.image, frame: $0.frame.offsetBy(dx: textX, dy: y + gap), delay: $0.delay + (chip == nil ? 0 : 0.08), angle: $0.angle) }
            return y + gap + text.height
        }

        switch layout {
        case "full", "bottom":
            photo = cropped(W / H, closest: 0.85)
            frame = CGRect(x: 0, y: 0, width: W, height: H)
            let low = layout == "bottom", h = CGFloat(photo!.height)
            let area = photo!.cropping(to: CGRect(x: 0, y: low ? h * 0.55 : h * 0.08, width: CGFloat(photo!.width), height: h * 0.3))
            let light = (area?.brightness ?? 0) > 0.62
            veil = (low, light)
            let bg: RGB = light ? .white : .ink
            background = bg
            _ = low ? write(bottom: safeBottom, maxHeight: 430, size: index == 0 ? 128 : 112, on: bg, shadow: true)
                : write(top: safeTop, maxHeight: 430, size: index == 0 ? 128 : 112, on: bg, shadow: true)
        case "sticker":
            photo = cropped(W / H, closest: 0.85)
            frame = CGRect(x: 0, y: 0, width: W, height: H)
            background = .ink
            pieces += stickers(scene.caption, look: look, bottom: safeBottom - 20)
        case "split":
            let edge: CGFloat = 1090
            photo = cropped(W / (edge + 60))
            frame = CGRect(x: 0, y: 0, width: W, height: edge + 60)
            mask = look.shape == "round" ? .none : .slant
            _ = write(top: edge + 90, maxHeight: safeBottom - edge - 90 - (scene.label.trimmed.isEmpty ? 0 : 92), size: 130, on: background)
        case "card", "circle":
            let end = write(top: safeTop, maxHeight: 330, size: 108, on: background, center: layout == "circle")
            let room = CGRect(x: 60, y: end + 60, width: W - 120, height: 1600 - end - 60)
            if layout == "circle" {
                photo = cropped(1)
                let side = min(room.width, room.height)
                frame = CGRect(x: (W - side) / 2, y: room.minY, width: side, height: side)
                mask = .circle
            } else {
                photo = cropped(room.width / room.height)
                frame = fitted(photo!, in: room)
                mask = .rounded(look.radius, tilt: look.motion == "playful" ? (index % 2 == 0 ? -2.4 : 2.4) : 0)
            }
        case "closing":
            let price = info.displayPrice
            let end = write(top: safeTop, maxHeight: 300, size: 104, on: background, center: true)
            let name = plain(copy.productName, look: look, width: textWidth, size: 54, color: background.textColor)
            let tag = price.isEmpty ? nil : label(price, look: look, fill: background.contrast(look.accent) > background.contrast(look.pop) ? look.accent : look.pop, size: 84)
            let nameSize = CGSize(width: CGFloat(name.width) / 2, height: CGFloat(name.height) / 2)
            let tagSize = tag.map { CGSize(width: CGFloat($0.width) / 2, height: CGFloat($0.height) / 2) } ?? .zero
            let foot = nameSize.height + (tag == nil ? 0 : tagSize.height + 18)
            let room = CGRect(x: 90, y: end + 50, width: W - 180, height: 1540 - foot - 40 - end - 50)
            if asset == nil {
                frame = CGRect(x: room.minX, y: 760, width: room.width, height: 0)
            } else if look.shape == "round" {
                photo = cropped(1)
                let side = min(room.width, room.height)
                frame = CGRect(x: (W - side) / 2, y: room.minY, width: side, height: side)
                mask = .circle
            } else {
                photo = cropped(room.width / room.height)
                frame = fitted(photo!, in: room)
                mask = .rounded(look.radius, tilt: 0)
            }
            let y = frame.maxY + 40
            // 오른쪽 버튼에 가리지 않게 글자 영역의 가운데에 놓는다.
            let mid = textX + textWidth / 2
            pieces.append(Piece(image: name, frame: CGRect(x: mid - nameSize.width / 2, y: y, width: nameSize.width, height: nameSize.height), delay: 0.35))
            if let tag { pieces.append(Piece(image: tag, frame: CGRect(x: mid - tagSize.width / 2, y: y + nameSize.height + 18, width: tagSize.width, height: tagSize.height), delay: 0.55, angle: look.motion == "playful" ? -3 : 0)) }
        default:
            _ = write(middle: 860, maxHeight: 760, size: 190, on: background, center: look.type == "elegant")
            if layout == "band" {
                let words = scene.label.trimmed.isEmpty ? copy.productName : scene.label.trimmed
                let fills = [background.contrast(look.page) > 1.3 ? look.page : RGB.ink, .ink]
                ribbons = fills.map { (plain(String(repeating: "\(words)  ✦  ", count: max(4, 60 / max(1, words.count))), look: look, width: 6000, size: 62, color: $0.textColor), $0) }
            }
        }
        // 음성 모델의 라이선스는 AI가 만든 음성임을 알리도록 정한다.
        let notice = [asset?.staged == true && photo != nil ? "AI로 연출한 이미지" : nil, voiced ? "AI 음성" : nil].compactMap { $0 }.joined(separator: " · ")
        if !notice.isEmpty {
// 사진 위에서는 밝기와 상관없이 읽히게 짙은 상자를 깐다.
            let image = veil != nil || layout == "sticker" ? label(notice, look: look, fill: .ink, size: 26)
                : plain(notice, look: look, width: 500, size: 26, color: background.textColor, simple: true)
            pieces.append(Piece(image: image, frame: CGRect(x: textX, y: 1612, width: CGFloat(image.width) / 2, height: CGFloat(image.height) / 2), delay: 0, still: true))
        }

        let strong: CGFloat = look.motion == "smooth" ? 0.10 : 0.17
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        let moves: [((CGFloat, CGFloat), (CGPoint, CGPoint))] = [
            ((1, 1 + strong), (at(0.5, 0.5), at(0.5, 0.48))),
            ((1 + strong, 1 + strong), (at(0.42, 0.5), at(0.58, 0.5))),
            ((1 + strong * 1.3, 1), (at(0.5, 0.5), at(0.5, 0.5))),
            ((1 + strong, 1 + strong), (at(0.5, 0.42), at(0.5, 0.58))),
            ((1 + strong, 1 + strong * 1.4), (at(0.57, 0.5), at(0.45, 0.5))),
        ]
        let move = isLast ? moves[0] : moves[(index + look.seed) % moves.count]
        let cuts: [Cut] = switch look.motion {
        case "smooth": [.fade, .up, .iris]
        case "playful": [.iris, .left, .wipe, .up]
        default: [.zoom, .wipe, .left]
        }
        return Scene(start: start, duration: duration, background: background, photo: photo, frame: frame, mask: mask, zoom: move.0, focus: move.1,
                     veil: veil.map { (bottom: $0.0, light: $0.1) }, pieces: pieces, ribbons: ribbons, cut: cuts[(index + look.seed) % cuts.count])
    }

    private static func fitted(_ photo: CGImage, in room: CGRect) -> CGRect {
        let scale = min(room.width / CGFloat(photo.width), room.height / CGFloat(photo.height))
        let size = CGSize(width: CGFloat(photo.width) * scale, height: CGFloat(photo.height) * scale)
        return CGRect(x: room.midX - size.width / 2, y: room.minY, width: size.width, height: size.height)
    }

    /// 사진에서 상품이 있는 곳을 찾아, 상품이 잘리지 않으면서 카드를 크게 채우는 영역을 고른다.
    static func productCrop(_ photo: CGImage, preferred: CGFloat, closest: CGFloat = 0.6) -> CGRect {
        let w = CGFloat(photo.width), h = CGFloat(photo.height), full = CGRect(x: 0, y: 0, width: w, height: h)
        let request = VNGenerateObjectnessBasedSaliencyImageRequest()
        try? VNImageRequestHandler(cgImage: photo).perform([request])
        let boxes = (request.results?.first?.salientObjects ?? []).map(\.boundingBox)
        // 상품을 찾지 못하면 사진 전체를 상품으로 본다.
        let found = boxes.reduce(CGRect.null) { $0.union($1) }
        let box = found.isNull || found.width < 0.05 || found.height < 0.05 ? full
            : CGRect(x: found.minX * w, y: (1 - found.maxY) * h, width: found.width * w, height: found.height * h)
        // 여백을 둔 상품 크기. 사진보다 커질 수는 없다.
        let need = CGSize(width: min(w, box.width * 1.2), height: min(h, box.height * 1.2))
        for step in 0...10 {
            let aspect = preferred + (w / h - preferred) * CGFloat(step) / 10
            let largest = w / h > aspect ? CGSize(width: h * aspect, height: h) : CGSize(width: w, height: w / aspect)
            guard largest.width >= need.width - 1, largest.height >= need.height - 1 else { continue }
            // 화질이 떨어지지 않게 정한 비율보다 작게 자르지는 않는다.
            let scale = min(1, max(closest, need.width / largest.width, need.height / largest.height))
            let size = CGSize(width: largest.width * scale, height: largest.height * scale)
            return CGRect(x: min(max(0, box.midX - size.width / 2), w - size.width), y: min(max(0, box.midY - size.height / 2), h - size.height),
                          width: size.width, height: size.height).integral.intersection(full)
        }
        return full
    }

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

    private static func label(_ text: String, look: Look, fill: RGB, size: CGFloat) -> CGImage {
        var s = size
        while s > 24, NSAttributedString(string: text, attributes: attributes(look, size: s, color: .ink)).size().width > textWidth - s { s *= 0.92 }
        return picture(NSAttributedString(string: text, attributes: attributes(look, size: s, color: fill.textColor)), pad: CGSize(width: s * 0.5, height: s * 0.2), fill: fill, radius: look.radius)
    }

    private static func plain(_ text: String, look: Look, width: CGFloat, size: CGFloat, color: RGB, simple: Bool = false, shadow: Bool = false) -> CGImage {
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

    private static func layoutWords(_ caption: String, look: Look, width: CGFloat, height: CGFloat, size: CGFloat, color: RGB, mark: RGB, on bg: RGB, shadow: Bool, center: Bool)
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
    private static func stickers(_ caption: String, look: Look, bottom: CGFloat) -> [Piece] {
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
            let c: CGFloat = veil.light ? 1 : 0, strong: CGFloat = veil.light ? 0.62 : 0.66
            let colors = [strong, strong * 0.75, 0].map { CGColor(srgbRed: c, green: c, blue: c, alpha: $0) }
            if let shade = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: [0, 0.6, 1]) {
                ctx.drawLinearGradient(shade, start: CGPoint(x: 0, y: veil.bottom ? 0 : H), end: CGPoint(x: 0, y: veil.bottom ? H * 0.56 : H * 0.56), options: [])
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

    private static func drawFrame(_ time: Double, scenes: [Scene], look: Look, in ctx: CGContext) {
        let i = scenes.lastIndex { $0.start <= time } ?? 0
        let now = scenes[i], local = time - now.start, screen = CGRect(x: 0, y: 0, width: W, height: H)
        guard i > 0, local < transition else { return drawScene(now, at: local, look: look, in: ctx, first: i == 0) }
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

    // MARK: 파일 쓰기

    private static func write(scenes: [Scene], look: Look, seconds: Double, audio: [Float], to url: URL,
                              progress: @escaping @Sendable (Double) -> Void) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 10_000_000, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoExpectedSourceFrameRateKey: fps, AVVideoMaxKeyFrameIntervalKey: fps * 2,
            ],
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
        ])
        let sound = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: Audio.rate, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 192_000,
        ])
        video.expectsMediaDataInRealTime = false
        sound.expectsMediaDataInRealTime = false
        writer.add(video)
        writer.add(sound)
        guard writer.startWriting() else { throw AppError("영상 파일을 만들지 못했어요. (\(writer.error?.localizedDescription ?? "알 수 없음"))") }
        writer.startSession(atSourceTime: .zero)

        let frames = Int((seconds * Double(fps)).rounded()), chunk = 4410
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        var frame = 0, sample = 0
        while frame < frames || sample < audio.count {
            if Task.isCancelled { writer.cancelWriting(); throw CancellationError() }
            guard writer.status == .writing else { break }
            var worked = false
            if sample < audio.count, sound.isReadyForMoreMediaData {
                let end = min(audio.count, sample + chunk)
                if sound.append(try soundBuffer(audio[sample..<end], at: sample)) { sample = end; worked = true }
                if sample == audio.count { sound.markAsFinished() }
            }
            if frame < frames, video.isReadyForMoreMediaData, let pool = adaptor.pixelBufferPool {
                try autoreleasepool {
                    var buffer: CVPixelBuffer?
                    CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
                    guard let buffer else { throw AppError("영상을 그릴 메모리가 부족해요.") }
                    CVPixelBufferLockBaseAddress(buffer, [])
                    defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
                    guard let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height, bitsPerComponent: 8,
                                              bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: space,
                                              bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
                    else { throw AppError("영상을 그릴 메모리가 부족해요.") }
                    drawFrame(Double(frame) / Double(fps), scenes: scenes, look: look, in: ctx)
                    if adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(fps))) {
                        frame += 1
                        worked = true
                    }
                }
                if frame == frames { video.markAsFinished() }
                if frame % 10 == 0 { progress(Double(frame) / Double(frames)) }
            }
            if !worked { try? await Task.sleep(for: .milliseconds(3)) }
        }
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw AppError("영상을 저장하지 못했어요. 저장 공간을 확인해 주세요. (\(writer.error?.localizedDescription ?? "알 수 없음"))")
        }
        progress(1)
    }

    private static func soundBuffer(_ mono: ArraySlice<Float>, at position: Int) throws -> CMSampleBuffer {
        var stereo = [Int16]()
        stereo.reserveCapacity(mono.count * 2)
        for value in mono {
            let v = Int16(max(-1, min(1, value)) * 32767)
            stereo.append(v)
            stereo.append(v)
        }
        var format = AudioStreamBasicDescription(
            mSampleRate: Audio.rate, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
            mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 2, mBitsPerChannel: 16, mReserved: 0)
        var description: CMAudioFormatDescription?
        CMAudioFormatDescriptionCreate(allocator: nil, asbd: &format, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil,
                                       extensions: nil, formatDescriptionOut: &description)
        let bytes = stereo.count * 2
        var block: CMBlockBuffer?
        CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: bytes, blockAllocator: nil, customBlockSource: nil,
                                           offsetToData: 0, dataLength: bytes, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
        guard let block, let description else { throw AppError("소리를 만들지 못했어요.") }
        CMBlockBufferReplaceDataBytes(with: stereo, blockBuffer: block, offsetIntoDestination: 0, dataLength: bytes)
        var result: CMSampleBuffer?
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(
            allocator: nil, dataBuffer: block, formatDescription: description, sampleCount: mono.count,
            presentationTimeStamp: CMTime(value: CMTimeValue(position), timescale: CMTimeScale(Audio.rate)),
            packetDescriptions: nil, sampleBufferOut: &result)
        guard let result else { throw AppError("소리를 만들지 못했어요.") }
        return result
    }
}
