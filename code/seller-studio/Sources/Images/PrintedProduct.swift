import CoreImage

/// 글자가 인쇄된 상품(약 상자, 식품 봉지, 화장품)을 사진에서 오려 둔 것.
/// 이미지 모델은 작은 글자를 다시 그리면 반드시 틀린다. 그래서 상품은 그리게 하지 않고, 배경만 새로 그린 뒤 사진 속 상품을 그 자리에 다시 얹는다.
struct PrintedProduct: @unchecked Sendable {
    /// 상품 둘레만큼 자른 사진과, 상품인 곳이 흰 가림판. 크기가 같다.
    private let photo: CGImage, mask: CGImage
    /// 얼마나 온전히 오렸는지(0~1).
    let score: Double
    /// 사람 앞에 놓을 때 줄이는 정도. 한 손에 들어오는 상품이 사람 얼굴보다 커 보이지 않게 한다.
    var shrink = 1.0

    fileprivate static let context = CIContext()
    /// 사진 속 상품의 긴 변(px)이 이보다 짧으면 작은 글자가 흐리다고 알린다.
    static let clearSide = 600
    static let smallNote = "올린 사진 속 상품이 작아서 작은 글자가 흐릴 수 있어요. 상품이 \(clearSide)픽셀보다 크게 나온 사진을 쓰면 더 또렷해져요."
    /// 사진 속 상품의 긴 변(px).
    var side: Int { max(photo.width, photo.height) }
    var isSmall: Bool { side < Self.clearSide }

    /// 상품이 한 줄로 바닥에 서 있는 정도(0~1). 내려다보고 찍어 뒤에 놓인 상자의 밑이 높이 올라간 사진은 낮다.
    /// 그런 사진은 눈높이에서 찍은 장면에 놓으면 뒤쪽 상자가 떠 보인다.
    var footing: Double {
        let side = 120
        guard let small = mask.resized(to: CGSize(width: side, height: side)), let px = Plane.colors(small)?[1] else { return 1 }
        let feet = (0..<side).compactMap { x in (0..<side).last { px[x, $0] > 127 } }.map { Double($0 + 1) / Double(side) }
        return feet.isEmpty ? 1 : feet.reduce(0, +) / Double(feet.count)
    }

    /// `box`는 사진에서 상품이 있는 자리. 상품만 온전히 오려 낼 수 없으면 nil이다.
    init?(_ whole: CGImage, box: CGRect) {
        guard let cut = ProductCut(whole, box: box)?.grounded() else { return nil }
        self.init(cut)
    }

    private init(_ cut: ProductCut) { (photo, mask, score) = (cut.photo, cut.mask, cut.score) }

    /// 오린 그대로와, 잘못 딸려 온 것으로 보이는 곳을 지운 것들. 오려 낼 수 없으면 비어 있다.
    static func choices(_ whole: CGImage, box: CGRect) -> [PrintedProduct] {
        ProductCut.choices(whole, box: box).map { PrintedProduct($0.grounded()) }
    }

    /// 검사하지 않고도 쓸 수 있을 만큼 온전한지.
    var isWhole: Bool { score >= ProductCut.enough }

    /// 검사할 때 보여 줄, 연두색 바탕에 놓은 모습. 흰 조각과 검은 조각이 모두 잘 보이는 색이다.
    func sample() -> CGImage? {
        let edge = max(photo.width, photo.height) / 12, w = photo.width + edge * 2, h = photo.height + edge * 2
        guard let ctx = makeContext(w, h) else { return nil }
        ctx.setFillColor(CGColor(red: 0.6, green: 0.85, blue: 0.6, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let place = CGRect(x: edge, y: edge, width: photo.width, height: photo.height)
        ctx.clip(to: place, mask: mask)
        ctx.draw(photo, in: place)
        return ctx.makeImage()
    }

    /// 이 크기의 화면에 상품을 놓는다. `space`에 글자 자리가 적혀 있으면 그 자리를 비운다.
    /// `turn`은 몇 번째 이미지인지. 같은 상품이 거듭 나와도 똑같아 보이지 않게 자리와 크기를 조금씩 바꾼다.
    func stage(_ width: Int, _ height: Int, space: String = "", small: Bool = false, turn: Int = 0, person: Bool = false) -> Stage {
        // 사람이 있으면 얼굴과 손이 뭉개지지 않게 크게 그린다.
        let (width, height) = Self.fit(width, height, most: person ? 896 : 768)
        // 상품은 왼쪽 앞에 두고, 나머지 자리에 사람이 들어가게 한다. 상품 가운데가 화면 왼쪽 4분의 1보다 바깥이거나 오른쪽이면, 모델이 가운데 쪽에 똑같은 것을 하나 더 그린다.
        if person {
            let w = Double(photo.width) / Double(width), h = Double(photo.height) / Double(height), scale = min(0.36 / w, 0.4 / h) * [1, 0.88, 0.94][turn % 3] * shrink, middle = [0.29, 0.31, 0.3][turn % 3]
            return Stage(product: self, width: width, height: height, place: CGRect(x: middle - w * scale / 2, y: 0.9 - h * scale, width: w * scale, height: h * scale), small: small)
        }
        let centered = space.contains("centered"), side = centered ? 0 : [0, -0.06, 0.06][turn % 3], near = centered ? 1 : [1, 0.86, 0.94, 1, 0.8][turn % 5]
        // 세로로 긴 화면과 위에 글자가 오는 화면은 상품을 아래에 둔다.
        // 숏폼에서 두 줄 자막과 작은 설명이 상품 윗부분에 닿지 않게 한다.
        let (tall, bottom) = Double(width) / Double(height) < 0.6 ? (0.47, 0.88) : space.contains(#/upper third|top edge/#) ? (0.52, 0.88) : space.contains("centered") ? (0.6, 0.8) : (0.52, 0.86)
        let w = Double(photo.width) / Double(width), h = Double(photo.height) / Double(height), most = min(0.6 / w, tall / h)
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
        private func picture(_ side: Int) -> CGImage? { blend(over: CIImage(color: CIColor(red: 0.59, green: 0.59, blue: 0.59)), scale: Double(side) / Double(max(width, height)), gain: [1, 1, 1], shadow: 0) }

        /// 흰 바탕에 그림자만 있는 그림. 모델에 맡기지 않는다.
        func white() -> CGImage? { blend(over: CIImage(color: .white), scale: size, gain: [1, 1, 1], shadow: 0.35) }

        /// 완성한 이미지를 그린 크기보다 얼마나 크게 만들지. 사진이 크면 글자가 또렷하도록 크게 만든다.
        private var size: Double {
            let w = Double(width), long = Double(max(width, height)), full = Double(product.photo.width) / (place.width * w)
            return min((small ? 1100 : width == height ? 1600 : 1920) / long, max((small ? 860 : 1000) / w, full))
        }

        /// 모델이 장면의 빛으로 다시 그린 상품에, 사진 속 진짜 글자와 무늬를 같은 빛으로 입힌다. 그림자와 바닥에 비친 빛은 그린 그대로 쓴다.
        /// 그린 상품의 모양이 사진과 달라 글자가 어긋나면 nil이다.
        func relit(from drawn: CGImage) -> CGImage? {
            guard let flat = reference(), let cover = cover(), let light = ProductLight(flat: flat, cover: cover, drawn: drawn) else { return nil }
            CommandLog.note("[상품에 빛 입히기] 맞은 정도 \(String(format: "%.2f", light.score))")
            guard light.score >= ProductLight.enough else { return nil }
            let k = (Double(width) * size).rounded(.up) / Double(drawn.width), frame = CGRect(x: 0, y: 0, width: (Double(width) * size).rounded(), height: (Double(height) * size).rounded())
            let back = CIImage(cgImage: drawn).clampedToExtent().applyingFilter("CILanczosScaleTransform", parameters: ["inputScale": k])
            guard let back = PrintedProduct.context.createCGImage(back, from: frame, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!),
                  let item = blend(over: CIImage(color: CIColor(red: 0.59, green: 0.59, blue: 0.59)), scale: size, gain: [1, 1, 1], shadow: 0), let edge = self.cover(back.width, back.height) else { return nil }
            return light.dressed(item, edge, over: back)
        }

        /// 새로 그린 배경에 사진 속 상품을 다시 얹는다. 빛을 입히지 못했을 때만 쓴다.
        func restored(on drawn: CGImage) -> CGImage? {
            guard let before = picture(224), let after = drawn.resized(to: CGSize(width: before.width, height: before.height)), let here = cover(before.width, before.height) else { return nil }
            let gain = PrintedProduct.light(from: before, to: after, on: here) ?? [1, 1, 1]
            let dim = PrintedProduct.dimness(of: after, outside: here)
            // 배수를 정수 크기에 맞춰 가장자리에 빈 줄이 생기지 않게 한다.
            let k = (Double(width) * size).rounded(.up) / Double(drawn.width)
            return blend(over: CIImage(cgImage: drawn).clampedToExtent().applyingFilter("CILanczosScaleTransform", parameters: ["inputScale": k]), scale: size, gain: gain.map { $0 * (1 - dim * 0.3) }, shadow: 0.5, light: PrintedProduct.side(of: after), dim: dim)
        }

        private func blend(over back: CIImage, scale out: Double, gain: [CGFloat], shadow: CGFloat, light: CGFloat = 0, dim: CGFloat = 0) -> CGImage? {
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
            let edge = put(mask).cropped(to: area).composited(over: CIImage(color: .black)).applyingFilter("CIMorphologyMinimum", parameters: ["inputRadius": max(1, scale) + size * 0.003 * dim])
                .applyingFilter("CIGaussianBlur", parameters: ["inputRadius": max(0.7, scale * 0.5)])
            var back = back
            if shadow > 0 {
                // 상품이 떠 보이지 않게 바닥에 닿는 곳에 그림자를 겹친다. 넓고 옅은 것은 바닥에 퍼진 그늘, 좁고 짙은 것은 맞닿은 틈이다. 빛이 오는 쪽의 반대로 조금 민다.
                for (reach, drop, soft, dark) in [(0.3, 0.012, 0.026, shadow * 0.7), (0.1, 0.004, 0.005, shadow * 1.2)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
                    let fade = CIFilter(name: "CISmoothLinearGradient", parameters: ["inputPoint0": CIVector(x: 0, y: area.minY + area.height * 0.02), "inputPoint1": CIVector(x: 0, y: area.minY + area.height * reach),
                                                                                    "inputColor0": CIColor(red: dark, green: dark, blue: dark), "inputColor1": CIColor.black])!.outputImage!
                    let under = put(mask).cropped(to: area).transformed(by: .init(translationX: -light * size * soft, y: -size * drop)).composited(over: CIImage(color: .black))
                        .applyingFilter("CIGaussianBlur", parameters: ["inputRadius": size * soft]).applyingFilter("CIMultiplyCompositing", parameters: ["inputBackgroundImage": fade])
                    back = CIImage(color: CIColor(red: 0.06, green: 0.05, blue: 0.04)).applyingFilter("CIBlendWithMask", parameters: ["inputBackgroundImage": back, "inputMaskImage": under])
                }
            }
            if light != 0 {
                // 빛이 오는 쪽은 조금 밝게, 반대쪽과 바닥 쪽은 조금 어둡게 한다. 글자가 달라지지 않게 아주 완만하게만 바꾼다.
                func shade(_ a: CIVector, _ b: CIVector, _ from: CGFloat, _ to: CGFloat) -> CIImage {
                    CIFilter(name: "CILinearGradient", parameters: ["inputPoint0": a, "inputPoint1": b, "inputColor0": CIColor(red: from, green: from, blue: from), "inputColor1": CIColor(red: to, green: to, blue: to)])!.outputImage!
                }
                // 어두운 곳일수록 빛이 한쪽에서만 들어 밝기 차이가 크다.
                let deep = 0.06 + dim * 0.2
                let side = shade(CIVector(x: area.minX, y: 0), CIVector(x: area.maxX, y: 0), 1 - max(0, light) * deep, 1 + min(0, light) * deep)
                let floor = shade(CIVector(x: 0, y: area.minY), CIVector(x: 0, y: area.minY + area.height * 0.3), 0.96 - dim * 0.2, 1)
                for one in [side, floor] { item = item.applyingFilter("CIMultiplyCompositing", parameters: ["inputBackgroundImage": one]) }
                // 뒤쪽 배경의 빛이 상품의 가장자리에 살짝 번지게 한다.
                let inner = edge.applyingFilter("CIGaussianBlur", parameters: ["inputRadius": size * 0.004]).applyingFilter("CIColorInvert").applyingFilter("CIColorMatrix", parameters: ["inputRVector": CIVector(x: 0.25, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: 0.25, z: 0, w: 0), "inputBVector": CIVector(x: 0, y: 0, z: 0.25, w: 0)])
                item = back.applyingFilter("CIGaussianBlur", parameters: ["inputRadius": size * 0.02]).applyingFilter("CIBlendWithMask", parameters: ["inputBackgroundImage": item, "inputMaskImage": inner])
            }
            let made = item.applyingFilter("CIBlendWithMask", parameters: ["inputBackgroundImage": back, "inputMaskImage": edge])
            return PrintedProduct.context.createCGImage(made, from: frame, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
        }
    }

    /// 그림을 `cover`와 같은 크기로 줄인 점들(파랑, 초록, 빨강, 투명도 순서).
    private static func pixels(_ image: CGImage, like cover: CGImage) -> [UInt8]? {
        guard let ctx = makeContext(cover.width, cover.height) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: cover.width, height: cover.height))
        guard let px = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        return (0..<cover.height).flatMap { y in (0..<cover.width * 4).map { px[y * ctx.bytesPerRow + $0] } }
    }

    /// 배경이 어두운 정도(0~1). 보통 밝기의 장소는 0이다.
    private static func dimness(of drawn: CGImage, outside cover: CGImage) -> CGFloat {
        guard let px = pixels(drawn, like: cover), let inside = pixels(cover, like: cover) else { return 0 }
        var sum = 0.0, count = 0.0
        for i in stride(from: 0, to: px.count, by: 4) where inside[i + 1] < 5 { sum += Double(px[i + 2]) * 0.3 + Double(px[i + 1]) * 0.59 + Double(px[i]) * 0.11; count += 1 }
        return count > 0 ? min(1, max(0, 1.25 - sum / count / 80)) : 0
    }

    /// 빛이 오는 쪽. 왼쪽이면 -1, 오른쪽이면 1에 가깝다. 그림의 왼쪽과 오른쪽 가운데 어디가 밝은지로 짐작한다.
    private static func side(of drawn: CGImage) -> CGFloat {
        guard let ctx = makeContext(3, 2) else { return 0.01 }
        ctx.interpolationQuality = .medium
        ctx.draw(drawn, in: CGRect(x: 0, y: 0, width: 3, height: 2))
        guard let px = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return 0.01 }
        func bright(_ x: Int) -> CGFloat { (0..<2).reduce(0) { sum, y in (0..<3).reduce(sum) { $0 + CGFloat(px[y * ctx.bytesPerRow + x * 4 + $1]) } } / 1530 }
        let side = min(1, max(-1, (bright(2) - bright(0)) * 4))
        return side == 0 ? 0.01 : side
    }

    /// 새 장소의 빛에 맞게 상품의 밝기를 조금 바꾸는 배수. 색은 반만 따라가게 해서 상품의 색이 변하지 않게 한다.
    /// `cover`는 상품인 곳이 흰 그림이다. 상품 틈으로 보이는 배경까지 세면 상품의 색이 탁해진다.
    private static func light(from before: CGImage, to after: CGImage, on cover: CGImage) -> [CGFloat]? {
        guard let inside = pixels(cover, like: cover) else { return nil }
        func mean(_ image: CGImage) -> [CGFloat]? {
            guard let px = pixels(image, like: cover) else { return nil }
            var sum = [0.0, 0.0, 0.0], count = 0.0
            for i in stride(from: 0, to: px.count, by: 4) where inside[i + 1] > 250 { for c in 0..<3 { sum[c] += Double(px[i + 2 - c]) }; count += 1 }
            return count > 0 ? sum.map { CGFloat($0 / count) } : nil
        }
        guard let old = mean(before), let new = mean(after) else { return nil }
        // 상품에 거의 없는 색은 조금만 달라져도 배수가 크게 변한다. 그래서 밝기는 눈에 보이는 밝기로 견주고, 색은 상품에 있는 만큼만 따라간다.
        func seen(_ color: [CGFloat]) -> CGFloat { max(1, color[0] * 0.3 + color[1] * 0.59 + color[2] * 0.11) }
        let change = seen(new) / seen(old), bright = min(1.08, max(0.94, change)), most = max(1, old.max() ?? 1)
        return (0..<3).map { bright * (1 + (min(1.1, max(0.9, new[$0] / max(1, old[$0]) / change)) - 1) * 0.5 * old[$0] / most) }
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
    static func prompt(around scene: String, dark: Bool, person: ShootPerson? = nil, empty: Bool = false) -> String {
        // 상자와 낱장이 함께 있는데 장면에 "상자"만 적혀 있으면 모델이 낱장을 지우려다 상품까지 바꾼다.
        let scene = scene.replacing(#/^The same .*?(?=\b(resting|standing|lying|placed|sitting|set|on|in|at|against|beside|next)\b)/#) { _ in "The product " }
        return """
        Put the product from the reference image into a new scene: \(scene) The surface under the product is wide and flat and spans the full width of the frame, and the product really stands on it. \
        The product keeps exactly the same position, size, angle, outline, proportions, number of pieces and printing as in the reference image, but the studio light is gone. \
        It is photographed for real in this place and lit only by the light of this place, with the same light direction, color and softness as everything around it, natural shading on its sides, a soft contact shadow and color bounce from the surface. Nothing overlaps or touches the product. No other text, logos or packages. \
        \(person.map { "Nobody holds the product. Behind it, on the right side of the picture, is a person. " + portrait($0) + " " } ?? "")\(empty ? still.trimmed + " " : "")\
        \(dark ? "Moody low-key realistic premium photograph, dark background, one soft light from the side: the product has a lit side and a side falling into shadow, as dim as the things around it but still readable." : "Candid realistic lifestyle photograph, 50mm lens, natural depth of field, bright and well exposed, soft light reaches the front of the product.")
        """
    }
}
