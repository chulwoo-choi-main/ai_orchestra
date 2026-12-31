import CoreImage
import Vision

/// 글자가 인쇄된 상품(약 상자, 식품 봉지, 화장품)을 사진에서 오려 둔 것.
/// 이미지 모델은 작은 글자를 다시 그리면 반드시 틀린다. 그래서 상품은 그리게 하지 않고, 배경만 새로 그린 뒤 사진 속 상품을 그 자리에 다시 얹는다.
struct PrintedProduct: @unchecked Sendable {
    /// 상품 둘레만큼 자른 사진과, 상품인 곳이 흰 가림판. 크기가 같다.
    private let photo: CGImage, mask: CGImage
    /// 사람 앞에 놓을 때 줄이는 정도. 한 손에 들어오는 상품이 사람 얼굴보다 커 보이지 않게 한다.
    var shrink = 1.0

    fileprivate static let context = CIContext()
    /// 사진 속 상품의 긴 변(px)이 이보다 짧으면 작은 글자가 흐리다고 알린다.
    static let clearSide = 600
    static let smallNote = "올린 사진 속 상품이 작아서 작은 글자가 흐릴 수 있어요. 상품이 \(clearSide)픽셀보다 크게 나온 사진을 쓰면 더 또렷해져요."
    var isSmall: Bool { max(photo.width, photo.height) < Self.clearSide }

    /// `box`는 사진에서 상품이 있는 자리. 상품만 깨끗이 오려 낼 수 없으면 nil이다.
    init?(_ whole: CGImage, box: CGRect) {
        let full = CGRect(x: 0, y: 0, width: whole.width, height: whole.height), pad = max(box.width * full.width, box.height * full.height) * 0.04
        let area = box.place(in: whole).insetBy(dx: -pad, dy: -pad).intersection(full).integral
        guard let near = whole.cropping(to: area) else { return nil }
        // 둘레까지 보아야 잘 오려진다. 사람이 함께 찍혀 한 덩어리가 되면 상품 둘레만 다시 본다.
        let cuts = [Self.foreground(whole)?.cropping(to: area), Self.foreground(near)].compactMap(\.self).compactMap { mask in Self.extent(mask).map { (mask, $0) } }
        guard let (mask, extent) = cuts.first(where: { (0.3...0.93).contains($0.1.share) }) ?? cuts.last, extent.share > 0.3,
              let photo = near.cropping(to: extent.rect), let cut = mask.cropping(to: extent.rect), min(photo.width, photo.height) >= 40 else { return nil }
        (self.photo, self.mask) = (photo, cut)
    }

    /// 이 크기의 화면에 상품을 놓는다. `space`에 글자 자리가 적혀 있으면 그 자리를 비운다.
    /// `turn`은 몇 번째 이미지인지. 같은 상품이 거듭 나와도 똑같아 보이지 않게 자리와 크기를 조금씩 바꾼다.
    func stage(_ width: Int, _ height: Int, space: String = "", small: Bool = false, turn: Int = 0, person: Bool = false) -> Stage {
        // 사람이 있으면 얼굴과 손이 뭉개지지 않게 크게 그린다.
        let (width, height) = Self.fit(width, height, most: person ? 768 : 640)
        // 상품은 왼쪽 앞에 두고, 나머지 자리에 사람이 들어가게 한다. 상품 가운데가 화면 왼쪽 4분의 1보다 바깥이거나 오른쪽이면, 모델이 가운데 쪽에 똑같은 것을 하나 더 그린다.
        if person {
            let w = Double(photo.width) / Double(width), h = Double(photo.height) / Double(height), scale = min(0.44 / w, 0.52 / h) * [1, 0.88, 0.94][turn % 3] * shrink, middle = [0.29, 0.31, 0.3][turn % 3]
            return Stage(product: self, width: width, height: height, place: CGRect(x: middle - w * scale / 2, y: 0.94 - h * scale, width: w * scale, height: h * scale), small: small)
        }
        let centered = space.contains("centered"), side = centered ? 0 : [0, -0.06, 0.06][turn % 3], near = centered ? 1 : [1, 0.86, 0.94, 1, 0.8][turn % 5]
        // 세로로 긴 화면과 위에 글자가 오는 화면은 상품을 아래에 둔다.
        // 숏폼에서 두 줄 자막과 작은 설명이 상품 윗부분에 닿지 않게 한다.
        let (tall, bottom) = Double(width) / Double(height) < 0.6 ? (0.47, 0.88) : space.contains(#/upper third|top edge/#) ? (0.52, 0.88) : space.contains("centered") ? (0.6, 0.8) : (0.68, 0.86)
        let w = Double(photo.width) / Double(width), h = Double(photo.height) / Double(height), most = min(0.74 / w, tall / h)
        // 작은 사진은 덜 키운다. 너무 키우면 글자가 뭉개져 보인다.
        let scale = max(most * 0.67, min(most, 2.6)) * near
        return Stage(product: self, width: width, height: height, place: CGRect(x: 0.5 + side - w * scale / 2, y: bottom - h * scale, width: w * scale, height: h * scale), small: small)
    }

    /// 이미지 모델은 16의 배수가 아닌 참고 그림의 가장자리를 잘라 내고, 참고 그림과 크기가 같아야 상품 자리를 지키며 그릴 수 있다.
    /// 그래서 16의 배수로 정한 똑같은 크기로 보내고 받는다. 배경은 흐려서 나중에 키워도 괜찮다.
    private static func fit(_ width: Int, _ height: Int, most: Int) -> (Int, Int) {
        let ratio = Double(width) / Double(height), area = Double(min(width * height, most * most))
        let shape = [(1, 1), (5, 9), (5, 8), (2, 3), (4, 5), (5, 4)].min { abs(Double($0.0) / Double($0.1) - ratio) < abs(Double($1.0) / Double($1.1) - ratio) }!
        let times = Int((area / Double(256 * shape.0 * shape.1)).squareRoot().rounded())
        return (shape.0 * times * 16, shape.1 * times * 16)
    }

    /// 화면의 정한 자리에 놓은 상품. `place`는 화면의 왼쪽 위가 0, 오른쪽 아래가 1이다.
    struct Stage: Sendable {
        fileprivate let product: PrintedProduct
        let width: Int, height: Int
        fileprivate let place: CGRect
        /// 페이지에 작게 놓이는 이미지.
        fileprivate let small: Bool

        // MARK: 배경 그리기 전과 후

        /// 모델에 보낼 그림.
        func reference() -> CGImage? { picture(max(width, height)) }

        /// 상품 자리만 흰 그림. 모델이 이 자리를 건드리지 못하게 한다.
        func cover() -> CGImage? { cover(width, height) }

        /// 완성한 이미지와 같은 크기로, 상품 자리만 흰 그림.
        func matte(for image: CGImage) -> CGImage? { cover(image.width, image.height) }

        private func cover(_ width: Int, _ height: Int) -> CGImage? {
            guard let ctx = makeContext(width, height) else { return nil }
            let w = Double(width), h = Double(height)
            ctx.setFillColor(CGColor(gray: 0, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            ctx.draw(product.mask, in: CGRect(x: place.minX * w, y: (1 - place.maxY) * h, width: place.width * w, height: place.height * h))
            return ctx.makeImage()
        }

        /// 회색 바탕에 상품만 놓은 그림. 모델은 이 그림의 회색만 새 장소로 바꾼다. `side`는 긴 변이다.
        private func picture(_ side: Int) -> CGImage? { blend(over: CIImage(color: CIColor(red: 0.88, green: 0.88, blue: 0.88)), scale: Double(side) / Double(max(width, height)), gain: [1, 1, 1], shadow: 0) }

        /// 흰 바탕에 그림자만 있는 그림. 모델에 맡기지 않는다.
        func white() -> CGImage? { blend(over: CIImage(color: .white), scale: size, gain: [1, 1, 1], shadow: 0.35) }

        /// 완성한 이미지를 그린 크기보다 얼마나 크게 만들지. 사진이 크면 글자가 또렷하도록 크게 만든다.
        private var size: Double {
            let w = Double(width), long = Double(max(width, height)), full = Double(product.photo.width) / (place.width * w)
            return min((small ? 1100 : width == height ? 1600 : 1920) / long, max((small ? 860 : 1000) / w, full))
        }

        /// 새로 그린 배경에 사진 속 상품을 다시 얹는다.
        func restored(on drawn: CGImage) -> CGImage? {
            guard let before = picture(224), let after = drawn.resized(to: CGSize(width: before.width, height: before.height)), let gain = PrintedProduct.light(from: before, to: after, in: place) else { return nil }
            // 배수를 정수 크기에 맞춰 가장자리에 빈 줄이 생기지 않게 한다.
            let k = (Double(width) * size).rounded(.up) / Double(drawn.width)
            return blend(over: CIImage(cgImage: drawn).clampedToExtent().applyingFilter("CILanczosScaleTransform", parameters: ["inputScale": k]), scale: size, gain: gain, shadow: 0.5)
        }

        private func blend(over back: CIImage, scale out: Double, gain: [CGFloat], shadow: CGFloat) -> CGImage? {
            let photo = product.photo, mask = product.mask, frame = CGRect(x: 0, y: 0, width: (Double(width) * out).rounded(), height: (Double(height) * out).rounded())
            let size = min(frame.width, frame.height), scale = place.width * frame.width / CGFloat(photo.width)
            // Core Image는 왼쪽 아래가 0이다.
            let move = CGAffineTransform(translationX: place.minX * frame.width, y: (1 - place.maxY) * frame.height)
            func put(_ image: CGImage) -> CIImage { CIImage(cgImage: image).clampedToExtent().applyingFilter("CILanczosScaleTransform", parameters: ["inputScale": scale]).transformed(by: move) }
            let area = CGRect(x: 0, y: 0, width: CGFloat(photo.width) * scale, height: CGFloat(photo.height) * scale).applying(move)
            var item = put(photo)
            // 키운 사진은 글자의 가장자리를 조금 살린다.
            if scale > 1.1 { item = item.applyingFilter("CIUnsharpMask", parameters: ["inputRadius": min(3, scale), "inputIntensity": 0.6]) }
            item = item.applyingFilter("CIColorMatrix", parameters: ["inputRVector": CIVector(x: gain[0], y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: gain[1], z: 0, w: 0), "inputBVector": CIVector(x: 0, y: 0, z: gain[2], w: 0)])
            // 가장자리에 남은 옛 배경 색을 깎아 내고 부드럽게 섞는다.
            let edge = put(mask).cropped(to: area).composited(over: CIImage(color: .black)).applyingFilter("CIMorphologyMinimum", parameters: ["inputRadius": max(1, scale)])
                .applyingFilter("CIGaussianBlur", parameters: ["inputRadius": max(0.7, scale * 0.5)])
            var back = back
            if shadow > 0 {
                // 상품이 떠 보이지 않게, 바닥에 닿는 아래쪽 둘레에만 얇은 그림자를 더한다.
                let fade = CIFilter(name: "CISmoothLinearGradient", parameters: ["inputPoint0": CIVector(x: 0, y: area.minY + area.height * 0.02), "inputPoint1": CIVector(x: 0, y: area.minY + area.height * 0.2),
                                                                                "inputColor0": CIColor(red: shadow, green: shadow, blue: shadow), "inputColor1": CIColor.black])!.outputImage!
                let under = put(mask).cropped(to: area).transformed(by: .init(translationX: 0, y: -size * 0.008)).composited(over: CIImage(color: .black))
                    .applyingFilter("CIGaussianBlur", parameters: ["inputRadius": size * 0.008]).applyingFilter("CIMultiplyCompositing", parameters: ["inputBackgroundImage": fade])
                back = CIImage(color: CIColor(red: 0.06, green: 0.05, blue: 0.04)).applyingFilter("CIBlendWithMask", parameters: ["inputBackgroundImage": back, "inputMaskImage": under])
            }
            let made = item.applyingFilter("CIBlendWithMask", parameters: ["inputBackgroundImage": back, "inputMaskImage": edge])
            return PrintedProduct.context.createCGImage(made, from: frame, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
        }
    }

    /// 새 장소의 빛에 맞게 상품의 밝기를 조금 바꾸는 배수. 색은 반만 따라가게 해서 상품의 색이 변하지 않게 한다.
    private static func light(from before: CGImage, to after: CGImage, in place: CGRect) -> [CGFloat]? {
        func mean(_ image: CGImage) -> [CGFloat]? {
            guard let ctx = makeContext(image.width, image.height) else { return nil }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            guard let px = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
            let area = place.place(in: image).insetBy(dx: 4, dy: 4), row = ctx.bytesPerRow
            var sum = [0.0, 0.0, 0.0], count = 0.0
            for y in Int(area.minY)..<Int(area.maxY) { for x in Int(area.minX)..<Int(area.maxX) { for c in 0..<3 { sum[c] += Double(px[y * row + x * 4 + 2 - c]) }; count += 1 } }
            return count > 0 ? sum.map { CGFloat($0 / count) } : nil
        }
        guard let old = mean(before), let new = mean(after) else { return nil }
        let ratio = zip(new, old).map { $0 / max(1, $1) }, bright = min(1.08, max(0.82, ratio.reduce(0, +) / 3))
        return ratio.map { bright * (1 + (min(1.12, max(0.9, $0 / max(0.01, ratio.reduce(0, +) / 3))) - 1) * 0.5) }
    }

    // MARK: 오려 내기

    /// 맥의 배경 분리 기능으로 만든 가림판. 사진과 크기가 같다.
    fileprivate static func foreground(_ image: CGImage) -> CGImage? {
        let request = VNGenerateForegroundInstanceMaskRequest(), handler = VNImageRequestHandler(cgImage: image)
        guard (try? handler.perform([request])) != nil, let found = request.results?.first,
              let buffer = try? found.generateScaledMaskForImage(forInstances: found.allInstances, from: handler) else { return nil }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer), row = CVPixelBufferGetBytesPerRow(buffer)
        var gray = Data(count: w * h)
        for y in 0..<h {
            let line = base.advanced(by: y * row).assumingMemoryBound(to: Float.self)
            for x in 0..<w { gray[y * w + x] = UInt8(min(1, max(0, line[x])) * 255) }
        }
        return CGDataProvider(data: gray as CFData).flatMap {
            CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: w, space: CGColorSpace(name: CGColorSpace.linearGray)!, bitmapInfo: [], provider: $0, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        }
    }

    /// 가림판에서 흰 곳을 둘러싼 자리와, 그 자리에서 흰 곳의 비율.
    private static func extent(_ mask: CGImage) -> (rect: CGRect, share: Double)? {
        let w = mask.width, h = mask.height
        var px = [UInt8](repeating: 0, count: w * h)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpace(name: CGColorSpace.linearGray)!, bitmapInfo: 0) else { return nil }
        ctx.draw(mask, in: CGRect(x: 0, y: 0, width: w, height: h))
        var left = w, right = -1, top = h, bottom = -1, count = 0
        for y in 0..<h { for x in 0..<w where px[y * w + x] > 127 { (left, right, top, bottom) = (min(left, x), max(right, x), min(top, y), max(bottom, y)); count += 1 } }
        guard right > left, bottom > top else { return nil }
        let rect = CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)
        return (rect, Double(count) / (rect.width * rect.height))
    }
}

extension PhotoPart {
    /// 글자가 있는 부분은 새로 그리면 틀리므로, 작은 사진에서도 이 부분을 잘라 키운다.
    func enlarged(from photos: [CGImage], ratio: CGFloat) -> CGImage? {
        guard photos.indices.contains(photo), box.width > 0, box.height > 0 else { return nil }
        let image = photos[photo], w = CGFloat(image.width), h = CGFloat(image.height), place = box.place(in: image)
        // 너무 작게 자르면 뭉개지므로 둘레를 넓힌다.
        let width = min(w, h * ratio, max(place.width * 1.15, place.height * 1.15 * ratio, 130)), size = CGSize(width: width, height: width / ratio)
        let rect = CGRect(x: min(max(0, place.midX - size.width / 2), w - size.width), y: min(max(0, place.midY - size.height / 2), h - size.height), width: size.width, height: size.height).integral
        guard let cut = image.cropping(to: rect) else { return nil }
        let scale = 900 / CGFloat(cut.width)
        if scale <= 1 { return cut }
        let big = CIImage(cgImage: cut).clampedToExtent().applyingFilter("CILanczosScaleTransform", parameters: ["inputScale": scale]).applyingFilter("CIUnsharpMask", parameters: ["inputRadius": min(3, scale), "inputIntensity": 0.6])
        return PrintedProduct.context.createCGImage(big, from: CGRect(x: 0, y: 0, width: 900, height: (CGFloat(cut.height) * scale).rounded(.down)))
    }
}

extension ImageEngine {
    /// 상품은 그대로 두고 배경만 새로 그리게 하는 말.
    static func prompt(around scene: String, dark: Bool, person: ShootPerson? = nil) -> String {
        // 상자와 낱장이 함께 있는데 장면에 "상자"만 적혀 있으면 모델이 낱장을 지우려다 상품까지 바꾼다.
        let scene = scene.replacing(#/^The same .*?(?=\b(resting|standing|lying|placed|sitting|set|on|in|at|against|beside|next)\b)/#) { _ in "The product " }
        return """
        Replace only the plain gray background with a new scene: \(scene) The surface under the product is wide and flat and spans the full width of the frame, and everything stands firmly on it. \
        Keep the product exactly the same: same position, same size, same angle, same number of pieces, same printing. Natural soft contact shadow directly under it. Nothing overlaps or touches the product. No other text, logos or packages. \
        \(person.map { "The product stands alone in the foreground close to the camera and nobody holds it. The right half of the picture, behind the product, is filled by a person. " + portrait($0) + " " } ?? "")\
        \(dark ? "Moody low-key realistic premium advertising photograph, dark background with deep soft shadows, large soft neutral white light from the front on the product." : "Bright, well exposed realistic premium advertising photograph, neutral white balance.")
        """
    }
}
