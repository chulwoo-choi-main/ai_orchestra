import AppKit

/// 장면 하나에 보일 화면. 사진이 여러 장이면 차례대로 겹치며 이어진다.
struct Footage {
    let photos: [CGImage]
    /// 사진마다 오려 둔 상품. 동영상 위에 그대로 얹어, 상품의 글자가 뭉개지지 않게 한다.
    let products: [CGImage?]
    /// 첫 사진 속 사람이 동작을 마친 모습.
    let ending: CGImage?
    /// 이 장면을 채우는 동영상. 하나마다 그림 파일이 시간 순서대로 들어 있고, 만들지 못한 것은 비어 있어 멈춘 사진을 쓴다.
    var clips: [[URL]] = []
    /// 동영상마다 원래 길이(초).
    var lengths: [Double] = []
    /// 동영상의 끝이 다음 동영상의 처음과 같아서 바로 이어지는지. 아니면 겹치며 넘어간다.
    var joined = false
    /// 처음 모습을 지키는 장면인지. 멈춰 보이지 않게 화면을 천천히 키운다.
    var calm = false
    /// 첫 사진에서 잘리거나 가리면 안 되는 자리.
    let keep: KeepArea
    /// 사람 둘이 겹쳐 보이지 않게, 사람이 나오는 화면은 겹치지 않고 바로 바꾼다.
    var hasPeople: Bool { !keep.heads.isEmpty }
    var moves: Bool { !clips.isEmpty }
    var size: CGSize { CGSize(width: photos[0].width, height: photos[0].height) }

    /// 사진 한 장을 알아볼 수 있는 가장 짧은 시간(초).
    static let shortest = 1.3
    static let blend = 0.5

    /// 첫 사진의 비율에 나머지 사진을 맞춘다. 사진이 바뀌어도 자리가 흔들리지 않는다.
    init?(_ assets: [Asset], ratio: CGFloat, closest: CGFloat) {
        guard let head = assets.first else { return nil }
        let area = head.image.productCrop(ratio, closest: closest, keeping: KeepArea(head.image, matte: head.matte).all), first = head.image.cropping(to: area) ?? head.image
        let own = CGFloat(first.width) / CGFloat(first.height)
        keep = KeepArea(first, matte: head.matte?.cropping(to: area))
        photos = [first] + assets.dropFirst().map { $0.image.filling(own) }
        ending = head.ending.flatMap { $0.width == head.image.width && $0.height == head.image.height ? $0 : $0.resized(to: CGSize(width: head.image.width, height: head.image.height)) }?.cropping(to: area)
        products = [head.matte?.cropping(to: area).flatMap(first.lifted)] + assets.dropFirst().map { _ in nil }
    }

    /// 움직이는 화면 위에 사진 속 상품을 그대로 얹는다.
    static func keep(_ product: CGImage?, on frame: CGImage) -> CGImage {
        guard let product, let ctx = makeContext(product.width, product.height) else { return frame }
        let area = CGRect(x: 0, y: 0, width: product.width, height: product.height)
        ctx.interpolationQuality = .high
        ctx.draw(frame, in: area)
        ctx.draw(product, in: area)
        return ctx.makeImage() ?? frame
    }

    /// 이 순간에 보일 사진과, 그 위에 겹쳐 나타나는 다음 사진.
    func look(at time: Double, of duration: Double) -> (now: CGImage, next: CGImage?, mix: CGFloat) {
        if moves {
            // 다음 장면과 겹치는 동안에도 멈추지 않게 한다.
            let each = (duration + ShortsRenderer.transition) / Double(clips.count), i = min(clips.count - 1, max(0, Int(time / each)))
            func frame(_ n: Int) -> CGImage {
                let clip = clips[n]
                if clip.isEmpty { return photos[n] }
                let lead = joined || n == 0 ? 0 : Self.blend, local = max(0, time - Double(n) * each + lead)
                // 사진 한 장을 움직인 동영상은 원래 빠르기보다 빨라지지 않게 한다.
                let part = local / (joined ? each : max(each + lead, lengths.indices.contains(n) ? lengths[n] : Motion.seconds))
                return CGImage.load(clip[min(clip.count - 1, Int(part * Double(clip.count)))]).map { Self.keep(joined ? nil : products[n], on: $0) } ?? photos[min(n, photos.count - 1)]
            }
            let left = Double(i + 1) * each - time
            if joined || hasPeople || i + 1 == clips.count || left >= Self.blend { return (frame(i), nil, 0) }
            return (frame(i), frame(i + 1), CGFloat(1 - left / Self.blend))
        }
        let each = duration / Double(photos.count), i = min(photos.count - 1, max(0, Int(time / each)))
        let left = Double(i + 1) * each - time
        guard i + 1 < photos.count, !hasPeople, left < Self.blend else { return (photos[i], nil, 0) }
        let t = 1 - left / Self.blend
        return (photos[i], photos[i + 1], CGFloat(t * t * (3 - 2 * t)))
    }
}

private extension CGImage {
    /// `matte`의 흰 자리만 남긴 그림. 동영상 속 상품이 조금 밀려도 겹쳐 보이지 않게 둘레까지 조금 넓게 남긴다.
    func lifted(by matte: CGImage) -> CGImage? {
        let area = CGRect(x: 0, y: 0, width: width, height: height), side = CGFloat(min(width, height))
        let mask = CIImage(cgImage: matte).clampedToExtent().applyingFilter("CIMorphologyMaximum", parameters: ["inputRadius": side * 0.006])
            .applyingFilter("CIGaussianBlur", parameters: ["inputRadius": side * 0.003]).cropped(to: area)
        let cut = CIImage(cgImage: self).applyingFilter("CIBlendWithMask", parameters: ["inputBackgroundImage": CIImage(color: .clear).cropped(to: area), "inputMaskImage": mask])
        return CIContext().createCGImage(cut, from: area, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
    }

    /// 상품이 잘리지 않게 비율을 맞춘다. 자를 수 없으면 같은 사진을 흐리게 깐 바탕의 가운데에 놓는다.
    func filling(_ ratio: CGFloat) -> CGImage {
        let cut = productCropped(ratio, keeping: KeepArea(self).all)
        let own = CGFloat(cut.width) / CGFloat(cut.height)
        if abs(own - ratio) < 0.03 { return cut }
        let w = CGFloat(own > ratio ? cut.width : Int(CGFloat(cut.height) * ratio)), h = (w / ratio).rounded()
        guard let ctx = makeContext(Int(w), Int(h)) else { return cut }
        ctx.interpolationQuality = .high
        func draw(_ image: CGImage, _ scale: CGFloat) {
            let size = CGSize(width: CGFloat(cut.width) * scale, height: CGFloat(cut.height) * scale)
            ctx.draw(image, in: CGRect(x: (w - size.width) / 2, y: (h - size.height) / 2, width: size.width, height: size.height))
        }
        draw(cut.scaled(maxSide: 20) ?? cut, max(w / CGFloat(cut.width), h / CGFloat(cut.height)) * 1.15)
        draw(cut, min(w / CGFloat(cut.width), h / CGFloat(cut.height)))
        return ctx.makeImage() ?? cut
    }
}
