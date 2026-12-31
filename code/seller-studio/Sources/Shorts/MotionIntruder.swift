import CoreGraphics
import Vision

/// 사람이 움직이는 동안 배경 가장자리에 없던 물건이 생겼는지 본다. 모델이 가끔 포스터나 간판 같은 것을 구석에 지어낸다. 맥이 바로 찾는다.
extension Motion {
    private static let grid = 48

    static func hasIntruder(_ clip: Clip, _ files: [URL]) -> Bool {
        guard clip.acts, let first = files.first.flatMap(CGImage.load) else { return false }
        return [0.3, 0.5, 0.7, 0.9, 1].contains { CGImage.load(files[Int(Double(files.count - 1) * $0)]).map { intrudes(from: first, to: $0) } ?? false }
    }

    /// 두 화면에서 사람이 없는 가장자리의 색이 크고 진하게 달라진 넓이가 화면의 1.5%를 넘는지. 카메라가 따라가거나 빛이 바뀐 차이는 색이 옅으므로 세지 않는다.
    static func intrudes(from first: CGImage, to later: CGImage) -> Bool {
        guard let a = cells(first), let b = cells(later) else { return false }
        let people = zip(person(first), person(later)).map { $0 || $1 }, side = grid / 7
        var changed = 0
        for y in 0..<grid { for x in 0..<grid where x < side || x >= grid - side || y < side / 2 {
            // 머리카락과 옷의 가장자리까지 사람으로 본다.
            let near = (-2...2).contains { dy in (-2...2).contains { dx in
                let (nx, ny) = (x + dx, y + dy)
                return (0..<grid).contains(nx) && (0..<grid).contains(ny) && people[ny * grid + nx]
            } }
            let old = a[y * grid + x], new = b[y * grid + x]
            if !near, zip(old, new).contains(where: { abs($0 - $1) > 0.3 }), vivid(new) - vivid(old) > 0.2 { changed += 1 }
        } }
        return Double(changed) / Double(grid * grid) > 0.015
    }

    /// 색이 진한 정도.
    private static func vivid(_ c: [Double]) -> Double { (c.max() ?? 0) - (c.min() ?? 0) }

    private static func cells(_ image: CGImage) -> [[Double]]? {
        guard let ctx = makeContext(grid, grid) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: grid, height: grid))
        guard let px = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        return (0..<grid * grid).map { i in (0..<3).map { Double(px[i / grid * ctx.bytesPerRow + i % grid * 4 + $0]) / 255 } }
    }

    private static func person(_ image: CGImage) -> [Bool] {
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .balanced
        try? VNImageRequestHandler(cgImage: image).perform([request])
        guard let buffer = request.results?.first?.pixelBuffer else { return [Bool](repeating: false, count: grid * grid) }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer)?.assumingMemoryBound(to: UInt8.self) else { return [Bool](repeating: false, count: grid * grid) }
        let w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer), row = CVPixelBufferGetBytesPerRow(buffer)
        return (0..<grid * grid).map { i in base[(i / grid * h + h / 2) / grid * row + (i % grid * w + w / 2) / grid] > 90 }
    }
}
