import AppKit
import Vision

extension ShortsRenderer {
    // MARK: 장면 준비

    static func makeScene(_ scene: ShortsCopy.Scene, copy: ShortsCopy, asset: Asset?, voiced: Bool, index: Int, isLast: Bool,
                                  look: Look, start: Double, duration: Double) throws -> Scene {
        var layout = scene.layout, pieces: [Piece] = [], ribbons: [(CGImage, RGB)] = [], veil: Veil?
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
        if isLast, scene.guide == nil { layout = "closing" }

        /// 작은 말과 자막을 위(또는 아래)부터 놓고 차지한 끝 위치를 돌려준다.
        func write(top: CGFloat? = nil, bottom: CGFloat? = nil, middle: CGFloat? = nil, maxHeight: CGFloat, size: CGFloat, on bg: RGB, shadow: Bool = false, center: Bool = false) -> CGFloat {
            let color = bg.textColor
            let mark = shadow ? (look.pop.contrast(bg) > look.accent.contrast(bg) ? look.pop : look.accent) : (bg.contrast(look.accent) > bg.contrast(look.pop) ? look.accent : look.pop)
            let text = layoutWords(scene.caption, look: look, width: textWidth, height: maxHeight, size: size, color: color, mark: mark, on: bg, shadow: shadow, center: center)
            let chip = scene.label.trimmed.isEmpty ? nil : label(scene.label.trimmed, look: look, fill: mark, size: 40)
            let gap: CGFloat = chip == nil ? 0 : 92
            let sub = scene.sub.trimmed.isEmpty ? nil : plain(scene.sub.trimmed.replacingOccurrences(of: "*", with: ""), look: look, width: textWidth, size: 50, color: color, shadow: shadow)
            let foot = sub.map { CGFloat($0.height) / 2 + 26 } ?? 0
            let y = top ?? bottom.map { $0 - text.height - gap - foot } ?? (middle! - (text.height + gap + foot) / 2)
            if let chip {
                let w = CGFloat(chip.width) / 2, h = CGFloat(chip.height) / 2
                pieces.append(Piece(image: chip, frame: CGRect(x: center ? textX + (textWidth - w) / 2 : textX, y: y, width: w, height: h), delay: 0))
            }
            pieces += text.pieces.map { Piece(image: $0.image, frame: $0.frame.offsetBy(dx: textX, dy: y + gap), delay: $0.delay + (chip == nil ? 0 : 0.08), angle: $0.angle) }
            if let sub {
                let w = CGFloat(sub.width) / 2
                pieces.append(Piece(image: sub, frame: CGRect(x: center ? textX + (textWidth - w) / 2 : textX, y: y + gap + text.height + 26, width: w, height: CGFloat(sub.height) / 2), delay: 0.45))
            }
            return y + gap + text.height + foot
        }

        switch layout {
        case "full", "bottom":
            photo = cropped(W / H, closest: 0.85)
            frame = CGRect(x: 0, y: 0, width: W, height: H)
            let low = layout == "bottom", h = CGFloat(photo!.height)
            let area = photo!.cropping(to: CGRect(x: 0, y: low ? h * 0.55 : h * 0.08, width: CGFloat(photo!.width), height: h * 0.3))
            let light = (area?.brightness ?? 0) > 0.62
            let bg: RGB = light ? .white : .ink
            background = bg
            _ = low ? write(bottom: safeBottom, maxHeight: 430, size: index == 0 ? 128 : 112, on: bg, shadow: true)
                : write(top: safeTop, maxHeight: 430, size: index == 0 ? 128 : 112, on: bg, shadow: true)
            // 가방 끈처럼 바탕과 밝기가 다른 물건이 글자 뒤에 있으면, 글자가 끝나는 곳까지 막을 진하게 깐다.
            let words = pieces.reduce(CGRect.null) { $0.union($1.frame) }.insetBy(dx: 0, dy: -30), scale = CGFloat(photo!.width) / W
            let place = CGRect(x: words.minX * scale, y: words.minY * scale, width: words.width * scale, height: words.height * scale)
            let behind: (dark: Double, light: Double) = photo!.cropping(to: place)?.tones ?? (dark: 0.5, light: 0.5)
            var need: Double = 1 - 0.36 / max(0.01, behind.light)
            if light { need = (0.74 - behind.dark) / max(0.01, 1 - behind.dark) }
            let base: Double = light ? 0.4 : 0.66, most: Double = light ? 0.72 : 0.8
            let solid: CGFloat? = need > base * 0.75 ? (low ? H - words.minY : words.maxY) : nil
            veil = Veil(bottom: low, light: light, strength: CGFloat(min(most, max(base, need))), solid: solid)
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
            let end = write(top: safeTop, maxHeight: 300, size: 104, on: background, center: true)
            let name = plain(copy.productName, look: look, width: textWidth, size: 54, color: background.textColor)
            let nameSize = CGSize(width: CGFloat(name.width) / 2, height: CGFloat(name.height) / 2)
            let room = CGRect(x: 90, y: end + 50, width: W - 180, height: 1540 - nameSize.height - 40 - end - 50)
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
        default:
            _ = write(middle: 860, maxHeight: layout == "band" ? 500 : 760, size: 190, on: background, center: look.type == "elegant")
            if layout == "band" {
                let words = copy.productName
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
        var move = isLast ? moves[0] : moves[(index + look.seed) % moves.count]
        if let guide = scene.guide {
            let near = 1 + strong
            move = switch guide.move {
            case "in": ((1, near), (at(0.5, 0.5), at(0.5, 0.5)))
            case "out": ((near, 1), (at(0.5, 0.5), at(0.5, 0.5)))
            case "left": ((near, near), (at(0.58, 0.5), at(0.42, 0.5)))
            case "right": ((near, near), (at(0.42, 0.5), at(0.58, 0.5)))
            case "up": ((near, near), (at(0.5, 0.58), at(0.5, 0.42)))
            case "down": ((near, near), (at(0.5, 0.42), at(0.5, 0.58)))
            default: ((1, 1.02), (at(0.5, 0.5), at(0.5, 0.5)))
            }
        }
        let cuts: [Cut] = switch look.motion {
        case "smooth": [.fade, .up, .iris]
        case "playful": [.iris, .left, .wipe, .up]
        default: [.zoom, .wipe, .left]
        }
        return Scene(start: start, duration: duration, background: background, photo: photo, frame: frame, mask: mask, zoom: move.0, focus: move.1,
                     veil: veil, pieces: pieces, ribbons: ribbons, cut: scene.guide?.hard == true ? .none : cuts[(index + look.seed) % cuts.count])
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
}
