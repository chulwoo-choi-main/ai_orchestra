import CoreGraphics

extension ShortsRenderer {
    /// 장면 하나의 사진, 글자, 바탕을 정한 자리에 놓는다. 새 구성은 `place`에 한 줄과 함수 하나를 더한다.
    struct SceneBuilder {
        let scene: ShortsCopy.Scene, productName: String, assets: [Asset], index: Int, isLast: Bool, look: Look, start: Double, duration: Double
        private var background = RGB.white, footage: Footage?, frame = CGRect.zero, mask = Mask.none, veil: Veil?
        private var clear: CGFloat = 0, drop: CGFloat = 0
        private var pieces: [Piece] = [], ribbons: [(CGImage, RGB)] = []

        init(scene: ShortsCopy.Scene, productName: String, assets: [Asset], index: Int, isLast: Bool, look: Look, start: Double, duration: Double) {
            (self.scene, self.productName, self.assets, self.index, self.isLast) = (scene, productName, assets, index, isLast)
            (self.look, self.start, self.duration) = (look, start, duration)
        }

        func build() -> Scene {
            var work = self
            work.place(layout)
            // 사진에 적힌 글자 위에 자막이 놓이면 둘 다 읽을 수 없으므로, 사진과 자막을 따로 놓는다.
            if work.coversWords { work = self; work.place("card") }
            // 사진을 돌리거나 옆으로 밀지 않는다. 멈춘 사진은 카메라가 천천히 다가가는 정도로만 움직인다.
            // 사람이 있으면 머리나 손이 화면 밖으로 밀려나지 않게 덜 다가간다.
            let people = work.footage?.hasPeople == true, reach: CGFloat = people ? 0.02 : 0.05, push = scene.guide?.move == "out" ? -reach : reach
            let cut: Cut = scene.guide.map { $0.hard ? .none : .fade } ?? (!people && (look.motion == "smooth" || index % 2 == 1) ? .fade : .none)
            return Scene(start: start, duration: duration, background: work.background, footage: work.footage, frame: work.frame, mask: work.mask, push: push,
                         veil: work.veil, pieces: work.pieces, ribbons: work.ribbons, cut: cut, clear: work.clear, drop: work.drop)
        }

        /// 실제로 쓸 구성. 사진이 없거나 비율이 맞지 않으면 바꾼다.
        private var layout: String {
            if isLast, scene.guide == nil { return "closing" }
            guard ShortsLayout.images[scene.layout] != nil else { return scene.layout }
            guard let photo = assets.first?.image else { return "type" }
            // 화면을 채우면 상품이 잘리는 사진은 카드로 보여 준다.
            if ["full", "bottom", "sticker"].contains(scene.layout) {
                let cut = photo.productCropped(W / H, closest: 0.85, keeping: KeepArea(photo, matte: assets.first?.matte).all)
                if abs(CGFloat(cut.width) / CGFloat(cut.height) - W / H) > 0.03 { return "card" }
            }
            return scene.layout
        }

        /// 화면을 채운 등록 사진에서, 사진에 적힌 글자를 자막이 가리는지. 새로 그린 이미지는 글자 자리를 비워 두고 그렸으므로 보지 않는다.
        private var coversWords: Bool {
            guard let footage, frame.width == W, frame.height == H else { return false }
            return zip(footage.photos, assets).contains { photo, asset in
                guard !asset.staged else { return false }
                let scale = CGFloat(photo.width) / W, words = photo.textBoxes
                return pieces.contains { piece in words.contains { $0.intersects(piece.frame.insetBy(dx: -12, dy: -12).applying(.init(scaleX: scale, y: scale))) } }
            }
        }

        private mutating func place(_ layout: String) {
            background = ["type", "band"].contains(scene.layout) ? (index % 2 == 0 ? look.accent : look.pop) : [look.accent, look.page, look.pop][(index + look.seed) % 3]
            switch layout {
            case "full": fullPhoto(low: false)
            case "bottom": fullPhoto(low: true)
            case "sticker": sticker()
            case "split": split()
            case "card", "circle": card(round: layout == "circle")
            case "closing": closing()
            default: words(band: layout == "band")
            }
        }

        // MARK: 구성

        /// 화면 가득한 사진과 그 위의 글자.
        private mutating func fullPhoto(low: Bool) {
            guard let shot = fill() else { return }
            let photo = shot.photos[0], size = shot.size
            let area = photo.cropping(to: CGRect(x: 0, y: size.height * (low ? 0.55 : 0.08), width: size.width, height: size.height * 0.3))
            let light = (area?.brightness ?? 0) > 0.62, big: CGFloat = index == 0 ? 128 : 112
            background = light ? .white : .ink
            if low { write(bottom: safeBottom, maxHeight: 430, size: big, shadow: true) } else { write(top: safeTop, maxHeight: 430, size: big, shadow: true) }
            veil = shade(over: photo, low: low, light: light)
        }

        /// 가방 끈처럼 바탕과 밝기가 다른 물건이 글자 뒤에 있으면, 글자가 끝나는 곳까지 막을 진하게 깐다.
        private func shade(over photo: CGImage, low: Bool, light: Bool) -> Veil {
            let words = pieces.reduce(CGRect.null) { $0.union($1.frame) }.insetBy(dx: 0, dy: -30), scale = CGFloat(photo.width) / W
            let behind = photo.cropping(to: words.applying(.init(scaleX: scale, y: scale)))?.tones ?? (dark: 0.5, light: 0.5)
            let need = light ? (0.74 - behind.dark) / max(0.01, 1 - behind.dark) : 1 - 0.36 / max(0.01, behind.light)
            let base = light ? 0.4 : 0.66, most = light ? 0.72 : 0.8
            return Veil(bottom: low, light: light, strength: min(most, max(base, need)), solid: need > base * 0.75 ? (low ? H - words.minY : words.maxY) : nil)
        }

        private mutating func sticker() {
            fill()
            background = .ink
            // 머리 위가 비어 있으면 그 자리에 붙여, 손과 상품을 가리지 않게 한다.
            // 자리가 조금 모자라면 빈 배경을 늘여 화면을 그만큼 내린다.
            clear = footage.map { shot in (shot.keep.heads.map(\.minY).min() ?? 0) * W / shot.size.width - 20 } ?? 0
            let lack = 140 - (clear - stickerTop)
            drop = clear >= 130 && lack > 0 && lack <= 150 && assets.first?.staged == true ? lack : 0
            let room = clear + drop - stickerTop
            pieces += room >= 110 ? stickers(scene.caption, look: look, top: stickerTop, height: min(420, room)) : stickers(scene.caption, look: look, bottom: safeBottom - 20)
        }

        /// 위는 사진, 아래는 글자.
        private mutating func split() {
            // 이 구성의 그림은 정사각형으로 그리므로, 자를 것이 없게 자리도 정사각형으로 둔다.
            let edge = W - 60
            footage = shot(1)
            frame = CGRect(x: 0, y: 0, width: W, height: W)
            // 비스듬한 틀은 오른쪽 아래를 자른다. 상품이나 얼굴이 거기 있으면 곧게 둔다.
            let core = footage?.keep.core ?? .null, side = footage?.size.width ?? 1
            let cuts = !core.isNull && core.maxY / side > 1 - 110 / W * core.maxX / side - 0.015
            mask = look.shape == "round" || cuts ? .none : .slant
            write(top: edge + 90, maxHeight: safeBottom - edge - 90 - (scene.label.trimmed.isEmpty ? 0 : 92), size: 130)
        }

        private mutating func card(round: Bool) {
            let end = write(top: safeTop, maxHeight: 330, size: 108, center: round)
            photo(in: CGRect(x: 60, y: end + 60, width: W - 120, height: 1600 - end - 60), round: round)
        }

        /// 마지막 장면. 사진 아래에 상품명을 놓는다.
        private mutating func closing() {
            let end = write(top: safeTop, maxHeight: 300, size: 104, center: true)
            let name = plain(productName, look: look, width: textWidth, size: 54, color: background.textColor), size = Self.half(name)
            let room = CGRect(x: 90, y: end + 50, width: W - 180, height: 1540 - size.height - 40 - end - 50)
            if assets.isEmpty { frame = CGRect(x: room.minX, y: 760, width: room.width, height: 0) } else { photo(in: room, round: look.shape == "round") }
            // 오른쪽 버튼에 가리지 않게 글자 영역의 가운데에 놓는다.
            pieces.append(Piece(image: name, frame: CGRect(origin: CGPoint(x: textX + textWidth / 2 - size.width / 2, y: frame.maxY + 40), size: size), delay: 0.35))
        }

        /// 사진 없이 큰 글자만. `band`면 상품명이 흐르는 띠를 두른다.
        private mutating func words(band: Bool) {
            write(middle: 860, maxHeight: band ? 500 : 760, size: 190, center: look.type == "elegant")
            guard band else { return }
            let line = String(repeating: "\(productName)  ✦  ", count: max(4, 60 / max(1, productName.count)))
            ribbons = [background.contrast(look.page) > 1.3 ? look.page : .ink, .ink].map { (plain(line, look: look, width: 6000, size: 62, color: $0.textColor), $0) }
        }

        // MARK: 사진 놓기

        private func shot(_ ratio: CGFloat, closest: CGFloat = 1) -> Footage? { Footage(assets, ratio: ratio, closest: closest) }

        /// 화면을 사진으로 채운다.
        @discardableResult private mutating func fill() -> Footage? {
            // 새로 그린 이미지는 글자 자리를 비워 두고 그렸으므로 상품 쪽으로 당기지 않는다.
            footage = shot(W / H, closest: assets.first?.staged == true ? 1 : 0.85)
            frame = CGRect(x: 0, y: 0, width: W, height: H)
            return footage
        }

        /// 남은 자리에 둥글거나 네모난 사진을 놓는다.
        private mutating func photo(in room: CGRect, round: Bool) {
            footage = shot(round ? 1 : room.width / room.height)
            // 동그란 틀에 얼굴이나 상품이 잘리면 네모난 틀에 놓는다.
            let round = round && footage.map { $0.keep.fitsCircle(CGRect(origin: .zero, size: $0.size)) && (!$0.keep.product.isNull || $0.photos.allSatisfy(\.fitsCircle)) } != false
            if round {
                let side = min(room.width, room.height)
                (frame, mask) = (CGRect(x: (W - side) / 2, y: room.minY, width: side, height: side), .circle)
            } else if let size = footage?.size {
                let scale = min(room.width / size.width, room.height / size.height), width = size.width * scale
                (frame, mask) = (CGRect(x: room.midX - width / 2, y: room.minY, width: width, height: size.height * scale), .rounded(look.radius))
            }
        }

        // MARK: 글자 놓기

        /// 글자 그림은 두 배 크기로 그려 둔다.
        private static func half(_ image: CGImage) -> CGSize { CGSize(width: CGFloat(image.width) / 2, height: CGFloat(image.height) / 2) }

        /// 작은 말, 자막, 작은 설명을 위(또는 아래, 가운데)에 맞춰 놓고 차지한 끝 위치를 돌려준다.
        @discardableResult
        private mutating func write(top: CGFloat? = nil, bottom: CGFloat = 0, middle: CGFloat? = nil, maxHeight: CGFloat, size: CGFloat, shadow: Bool = false, center: Bool = false) -> CGFloat {
            let color = background.textColor
            let mark = shadow ? (look.pop.contrast(background) > look.accent.contrast(background) ? look.pop : look.accent) : (background.contrast(look.accent) > background.contrast(look.pop) ? look.accent : look.pop)
            let text = layoutWords(scene.caption, look: look, width: textWidth, height: maxHeight, size: size, color: color, mark: mark, on: background, shadow: shadow, center: center)
            let chip = scene.label.trimmed.isEmpty ? nil : label(scene.label.trimmed, look: look, fill: mark, size: 40)
            let sub = scene.sub.trimmed.isEmpty ? nil : plain(scene.sub.trimmed.replacingOccurrences(of: "*", with: ""), look: look, width: textWidth, size: 50, color: color, shadow: shadow)
            let gap: CGFloat = chip == nil ? 0 : 92, foot = sub.map { Self.half($0).height + 26 } ?? 0, tall = text.height + gap + foot
            let y = top ?? middle.map { $0 - tall / 2 } ?? bottom - tall
            func place(_ image: CGImage, _ y: CGFloat, _ delay: Double) {
                let size = Self.half(image)
                pieces.append(Piece(image: image, frame: CGRect(origin: CGPoint(x: center ? textX + (textWidth - size.width) / 2 : textX, y: y), size: size), delay: delay))
            }
            if let chip { place(chip, y, 0) }
            pieces += text.pieces.map { Piece(image: $0.image, frame: $0.frame.offsetBy(dx: textX, dy: y + gap), delay: $0.delay + (chip == nil ? 0 : 0.08), angle: $0.angle) }
            if let sub { place(sub, y + gap + text.height + 26, 0.45) }
            return y + tall
        }
    }
}
