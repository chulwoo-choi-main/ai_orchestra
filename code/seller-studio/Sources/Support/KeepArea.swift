import CoreGraphics
import Vision

/// 틀에 맞춰 자르거나 글자를 얹을 때 잘리거나 가리면 안 되는 자리. 좌표는 그림의 왼쪽 위에서부터 잰 픽셀이다.
struct KeepArea {
    /// 머리카락까지 넣은 얼굴.
    let heads: [CGRect]
    /// 사진 그대로 얹은 상품.
    let product: CGRect
    /// 몸까지 넣은 전체. 비어 있으면 지킬 것을 찾지 못한 것이다.
    let all: CGRect

    /// 얼굴과 상품만. 몸은 화면 아래로 이어져도 자연스럽다.
    var core: CGRect { heads.reduce(product) { $0.union($1) } }

    init(_ image: CGImage, matte: CGImage? = nil) {
        let size = CGSize(width: image.width, height: image.height), full = CGRect(origin: .zero, size: size)
        let face = VNDetectFaceRectanglesRequest(), body = VNDetectHumanRectanglesRequest()
        body.upperBodyOnly = true
        try? VNImageRequestHandler(cgImage: image).perform([face, body])
        func area(_ box: CGRect) -> CGRect { CGRect(x: box.minX * size.width, y: (1 - box.maxY) * size.height, width: box.width * size.width, height: box.height * size.height) }
        heads = (face.results ?? []).filter { $0.confidence > 0.6 }.map { found in
            // 찾은 얼굴은 눈썹부터 턱까지라 머리카락이 빠져 있다.
            let box = area(found.boundingBox)
            return CGRect(x: box.minX - box.width * 0.35, y: box.minY - box.height * 0.75, width: box.width * 1.7, height: box.height * 1.85).intersection(full)
        }
        product = matte?.whiteArea(in: size) ?? .null
        let bodies = heads.isEmpty ? [] : (body.results ?? []).filter { $0.confidence > 0.6 }.map { area($0.boundingBox).intersection(full) }
        all = bodies.reduce(heads.reduce(product) { $0.union($1) }) { $0.union($1) }
    }

    /// 이 틀 안의 동그라미로 잘라도 얼굴과 상품이 온전한지.
    func fitsCircle(_ frame: CGRect) -> Bool {
        if core.isNull { return true }
        let side = min(frame.width, frame.height) / 2
        return [(core.minX, core.minY), (core.maxX, core.minY), (core.minX, core.maxY), (core.maxX, core.maxY)].allSatisfy { hypot($0.0 - frame.midX, $0.1 - frame.midY) <= side }
    }
}

extension CGImage {
    /// 사진에 적힌 글자의 자리. 좌표는 왼쪽 위에서부터 잰 픽셀이다.
    var textBoxes: [CGRect] {
        let text = VNRecognizeTextRequest(), w = CGFloat(width), h = CGFloat(height)
        text.recognitionLanguages = ["ko-KR", "en-US"]
        text.usesLanguageCorrection = false
        try? VNImageRequestHandler(cgImage: self).perform([text])
        return (text.results ?? []).filter { ($0.topCandidates(1).first.map { $0.confidence >= 0.3 && $0.string.count >= 2 }) ?? false }
            .map { CGRect(x: $0.boundingBox.minX * w, y: (1 - $0.boundingBox.maxY) * h, width: $0.boundingBox.width * w, height: $0.boundingBox.height * h) }
    }

    /// 가운데 동그라미로 잘라도 앞에 있는 물건이 온전한지. 등록한 사진은 상품 자리를 따로 알지 못하므로 맥의 배경 분리 기능으로 찾는다. 찾지 못하면 온전한 것으로 본다.
    var fitsCircle: Bool {
        let request = VNGenerateForegroundInstanceMaskRequest(), handler = VNImageRequestHandler(cgImage: self)
        guard (try? handler.perform([request])) != nil, let found = request.results?.first,
              let mask = try? found.generateScaledMaskForImage(forInstances: found.allInstances, from: handler) else { return true }
        CVPixelBufferLockBaseAddress(mask, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(mask, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(mask) else { return true }
        let w = CVPixelBufferGetWidth(mask), h = CVPixelBufferGetHeight(mask), line = CVPixelBufferGetBytesPerRow(mask), radius = Double(min(w, h)) / 2
        var all = 0, cut = 0
        for y in stride(from: 0, to: h, by: 4) {
            let row = base.advanced(by: y * line).assumingMemoryBound(to: Float.self)
            for x in stride(from: 0, to: w, by: 4) where row[x] > 0.5 {
                all += 1
                if hypot(Double(x) - Double(w) / 2, Double(y) - Double(h) / 2) > radius { cut += 1 }
            }
        }
        // 그림자나 가장자리의 작은 오차는 잘린 것으로 보지 않는다.
        return Double(cut) <= Double(all) * 0.005
    }
}

private extension CGImage {
    /// 흰 자리를 둘러싼 네모.
    func whiteArea(in size: CGSize) -> CGRect {
        let n = 96
        guard let ctx = makeContext(n, n) else { return .null }
        ctx.interpolationQuality = .high
        ctx.draw(self, in: CGRect(x: 0, y: 0, width: n, height: n))
        guard let px = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return .null }
        var box = CGRect.null
        for y in 0..<n { for x in 0..<n where px[y * ctx.bytesPerRow + x * 4] > 60 { box = box.union(CGRect(x: x, y: y, width: 1, height: 1)) } }
        return box.isNull ? box : box.applying(.init(scaleX: size.width / CGFloat(n), y: size.height / CGFloat(n)))
    }
}
