import CoreGraphics
import Vision

/// 사진에서 상품이나 사람이 있는 곳을 찾아 가림판(그곳이 흰 그림)으로 만든다.
enum CutFinder {
    /// 한 가지 색 바탕에 놓인 상품. 가장자리에서 바탕색을 따라 들어가며 지우고 남은 곳이다. 바탕이 한 가지 색이 아니면 nil이다.
    /// `limit`은 바탕색과 이만큼(0~255) 다르면 상품으로 본다는 뜻이다.
    static func apart(_ image: CGImage, limit: Int) -> CGImage? {
        let w = image.width, h = image.height
        guard w > 8, h > 8, let ctx = makeContext(w, h) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let px = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let row = ctx.bytesPerRow
        let rim = (0..<w).flatMap { [$0, (h - 1) * w + $0] } + (0..<h).flatMap { [$0 * w, $0 * w + w - 1] }
        func color(_ i: Int, _ c: Int) -> Int { Int(px[i / w * row + i % w * 4 + c]) }
        let ground = (0..<3).map { c in rim.map { color($0, c) }.sorted()[rim.count / 2] }
        func isGround(_ i: Int, _ limit: Int) -> Bool { (0..<3).allSatisfy { abs(color(i, $0) - ground[$0]) <= limit } }
        guard rim.count(where: { isGround($0, 10) }) * 10 > rim.count * 7 else { return nil }
        var mask = [UInt8](repeating: 255, count: w * h), next = rim.filter { isGround($0, limit) }
        for i in next { mask[i] = 0 }
        while let i = next.popLast() {
            let x = i % w, y = i / w
            for (near, ok) in [(i - 1, x > 0), (i + 1, x < w - 1), (i - w, y > 0), (i + w, y < h - 1)] where ok && mask[near] == 255 && isGround(near, limit) { mask[near] = 0; next.append(near) }
        }
        // 컵 손잡이 안쪽처럼 바깥과 이어지지 않은 바탕도 지운다. 흰 라벨과 헷갈리지 않게, 맥의 기능도 상품이 아니라고 본 곳만 지운다.
        var inside = CutGrid(width: w, height: h)
        inside.mark { mask[$0] == 255 && isGround($0, limit) }
        let holes = inside.pieces(atLeast: 0).filter { $0.cells.count * 250 > w * h }
        if !holes.isEmpty, let found = foreground(image) {
            var product = CutGrid(width: w, height: h)
            product.add(found, at: CGRect(x: 0, y: 0, width: w, height: h))
            for hole in holes where hole.cells.count(where: { !product.isSolid($0) }) * 10 > hole.cells.count * 8 { for i in hole.cells { mask[i] = 0 } }
        }
        return CutGrid.image(mask, w, h)
    }

    /// 맥의 배경 분리 기능으로 만든 가림판. 사진과 크기가 같다.
    static func foreground(_ image: CGImage) -> CGImage? {
        let request = VNGenerateForegroundInstanceMaskRequest(), handler = VNImageRequestHandler(cgImage: image)
        guard (try? handler.perform([request])) != nil, let found = request.results?.first,
              let buffer = try? found.generateScaledMaskForImage(forInstances: found.allInstances, from: handler) else { return nil }
        return gray(buffer)
    }

    /// 사람인 곳이 흰 그림. 사람이 없으면 nil이다.
    static func person(_ image: CGImage) -> CGImage? {
        let faces = VNDetectHumanRectanglesRequest(), request = VNGeneratePersonSegmentationRequest()
        faces.upperBodyOnly = true
        request.qualityLevel = .accurate
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        guard (try? VNImageRequestHandler(cgImage: image).perform([faces, request])) != nil, faces.results?.isEmpty == false, let buffer = request.results?.first?.pixelBuffer else { return nil }
        return gray(buffer)
    }

    private static func gray(_ buffer: CVPixelBuffer) -> CGImage? {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer), row = CVPixelBufferGetBytesPerRow(buffer)
        let isFloat = CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_OneComponent32Float
        var px = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h {
            let line = base.advanced(by: y * row)
            if isFloat { let line = line.assumingMemoryBound(to: Float.self); for x in 0..<w { px[y * w + x] = UInt8(min(1, max(0, line[x])) * 255) } }
            else { let line = line.assumingMemoryBound(to: UInt8.self); for x in 0..<w { px[y * w + x] = line[x] } }
        }
        return CutGrid.image(px, w, h)
    }
}
