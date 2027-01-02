import CoreGraphics
import CoreVideo
import Vision

/// 새로 그린 이미지의 상품 색을 등록한 사진에 맞춘다.
extension CGImage {
    /// 한 가지 색 상품의 채도를 사진에서 읽은 색에 맞춘다. 이미지 모델은 같은 상품도 바랜 색이나 진한 색으로 그릴 때가 있다.
    /// 상품과 같은 계열의 색만 바꾸므로 배경은 거의 그대로다. 상품이 잘 안 보이거나 차이가 작으면 손대지 않는다. 회색에 가깝게 바랜 이미지는 살리면 얼룩이 지므로 조금만 올린다.
    func toned(to color: RGB) -> CGImage {
        guard let hue = color.hue, let ctx = makeContext(width, height) else { return self }
        ctx.draw(self, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let raw = ctx.data else { return self }
        let px = raw.assumingMemoryBound(to: UInt8.self), row = ctx.bytesPerRow
        /// 색상 차이 20도까지는 모두, 40도까지는 조금씩 줄여 가며 바꾼다.
        func weight(_ p: UnsafeMutablePointer<UInt8>) -> (weight: Double, saturation: Double) {
            let b = Double(p[0]), g = Double(p[1]), r = Double(p[2]), top = max(r, g, b), range = top - min(r, g, b)
            guard top > 25, range > 0, range / top > 0.06 else { return (0, 0) }
            let h = (top == r ? (g - b) / range : top == g ? (b - r) / range + 2 : (r - g) / range + 4) * 60
            let gap = abs((h - hue + 540).truncatingRemainder(dividingBy: 360) - 180)
            return (min(1, max(0, (40 - gap) / 20)), range / top)
        }
        var found: [Double] = []
        for y in stride(from: 0, to: height, by: 4) {
            for x in stride(from: 0, to: width, by: 4) {
                let p = px + y * row + x * 4, w = weight(p)
                // 아주 밝은 곳은 상품보다 하늘이나 창문의 빛일 때가 많다.
                if w.weight == 1, max(p[0], p[1], p[2]) < 217 { found.append(w.saturation) }
            }
        }
        guard found.count * 16 > width * height / 33 else { return self }
        let ratio = min(1.3, max(0.5, color.saturation / found.sorted()[found.count / 2]))
        guard abs(ratio - 1) > 0.12 else { return self }
        for y in 0..<height {
            for x in 0..<width {
                let p = px + y * row + x * 4, w = weight(p)
                guard w.weight > 0 else { continue }
                // 밝기는 그대로 두고 회색에서 멀어지거나 가까워지게 한다. 밝기까지 바꾸면 흰 배경에 얼룩이 진다.
                let k = 1 + (ratio - 1) * w.weight, grey = 0.114 * Double(p[0]) + 0.587 * Double(p[1]) + 0.299 * Double(p[2])
                for c in 0..<3 { p[c] = UInt8(min(255, max(0, grey + (Double(p[c]) - grey) * k))) }
            }
        }
        return ctx.makeImage() ?? self
    }

    /// 화면 가장자리와 이어진 거의 흰 배경을 완전한 흰색으로 맞춘다. 상품과 그림자는 그대로 둔다.
    /// 오린 상품을 놓은 이미지처럼 가장자리가 이미 순백이면 손대지 않는다.
    func whitened() -> CGImage {
        guard let ctx = makeContext(width, height) else { return self }
        ctx.draw(self, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let raw = ctx.data else { return self }
        let px = raw.assumingMemoryBound(to: UInt8.self), row = ctx.bytesPerRow, low = 240, full = 251
        func isPure(_ x: Int, _ y: Int) -> Bool { let p = px + y * row + x * 4; return min(p[0], p[1], p[2]) == 255 }
        if (0..<width).allSatisfy({ isPure($0, 0) && isPure($0, height - 1) }), (0..<height).allSatisfy({ isPure(0, $0) && isPure(width - 1, $0) }) { return self }
        // 흰 상품은 가장자리도 배경만큼 밝아서, 맥이 찾은 상품 자리에는 번지지 않게 한다.
        let product = subject()
        var seen = [Bool](repeating: false, count: width * height), next: [Int] = []
        func visit(_ x: Int, _ y: Int) {
            guard x >= 0, y >= 0, x < width, y < height, !seen[y * width + x], product?[y * width + x] != true else { return }
            let p = px + y * row + x * 4
            guard Int(min(p[0], p[1], p[2])) >= low else { return }
            seen[y * width + x] = true
            next.append(y * width + x)
        }
        for x in 0..<width { visit(x, 0); visit(x, height - 1) }
        for y in 0..<height { visit(0, y); visit(width - 1, y) }
        while let at = next.popLast() {
            let x = at % width, y = at / width, p = px + y * row + x * 4
            // 그림자가 끝나는 곳에 금이 생기지 않게 조금씩 밝힌다.
            for c in 0..<3 { p[c] = UInt8(min(255, low + (Int(p[c]) - low) * (255 - low) / (full - low))) }
            visit(x - 1, y); visit(x + 1, y); visit(x, y - 1); visit(x, y + 1)
        }
        return ctx.makeImage() ?? self
    }

    /// 맥이 찾은 상품 자리. 찾지 못하면 nil.
    private func subject() -> [Bool]? {
        let request = VNGenerateForegroundInstanceMaskRequest(), handler = VNImageRequestHandler(cgImage: self)
        guard (try? handler.perform([request])) != nil, let found = request.results?.first,
              let mask = try? found.generateScaledMaskForImage(forInstances: found.allInstances, from: handler) else { return nil }
        CVPixelBufferLockBaseAddress(mask, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(mask, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(mask), CVPixelBufferGetWidth(mask) == width, CVPixelBufferGetHeight(mask) == height else { return nil }
        let line = CVPixelBufferGetBytesPerRow(mask)
        return (0..<height).flatMap { y in
            let p = base.advanced(by: y * line).assumingMemoryBound(to: Float.self)
            return (0..<width).map { p[$0] > 0.3 }
        }
    }

    /// 연분홍처럼 옅은 한 가지 색 상품의 색을 사진에서 읽은 색에 맞춘다. 이미지 모델은 옅은 색을 살구색이나 진한 분홍으로 그릴 때가 많다.
    /// 배경에도 비슷한 색이 많으므로 맥의 배경 분리 기능으로 상품 자리만 고친다. 저녁 장면의 분위기가 남도록 바꾸는 폭을 정해 둔다.
    func matched(to color: RGB) -> CGImage {
        let request = VNGenerateForegroundInstanceMaskRequest(), handler = VNImageRequestHandler(cgImage: self)
        guard (try? handler.perform([request])) != nil, let found = request.results?.first,
              let mask = try? found.generateScaledMaskForImage(forInstances: found.allInstances, from: handler), let ctx = makeContext(width, height) else { return self }
        ctx.draw(self, in: CGRect(x: 0, y: 0, width: width, height: height))
        CVPixelBufferLockBaseAddress(mask, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(mask, .readOnly) }
        guard let raw = ctx.data, let base = CVPixelBufferGetBaseAddress(mask), CVPixelBufferGetWidth(mask) == width, CVPixelBufferGetHeight(mask) == height else { return self }
        let px = raw.assumingMemoryBound(to: UInt8.self), row = ctx.bytesPerRow, line = CVPixelBufferGetBytesPerRow(mask), wanted = [color.b, color.g, color.r]
        let top = wanted.max()!, middle = (top + wanted.min()!) / 2
        /// 상품 자리에서 상품과 같은 쪽 색일수록 1에 가깝다. 흰 뚜껑과 그림자는 0에 가깝다.
        /// 몸통보다 훨씬 옅은 곳은 조명에 물든 흰 뚜껑이므로 뺀다. `pale`은 몸통의 채도다.
        func weight(_ x: Int, _ y: Int, _ p: UnsafeMutablePointer<UInt8>, pale: Double = 0.12) -> Double {
            let inside = Double(base.advanced(by: y * line).assumingMemoryBound(to: Float.self)[x])
            guard inside > 0.02 else { return 0 }
            let c = (0..<3).map { Double(p[$0]) / 255 }, high = c.max()!, range = high - c.min()!
            guard high > 0.12, range > 0 else { return 0 }
            // 두 색에서 회색을 뺀 나머지의 방향이 얼마나 같은지 본다.
            let mid = (high + c.min()!) / 2
            var dot = 0.0, a = 0.0, b = 0.0
            for i in 0..<3 { let u = c[i] - mid, v = wanted[i] - middle; dot += u * v; a += u * u; b += v * v }
            let same = dot / max(1e-9, (a * b).squareRoot())
            return inside * min(1, max(0, (same - 0.6) / 0.25)) * min(1, max(0, (range / high / pale - 0.45) / 0.3))
        }
        var body: [[Double]] = [[], [], []]
        for y in stride(from: 0, to: height, by: 4) {
            for x in stride(from: 0, to: width, by: 4) {
                let p = px + y * row + x * 4
                if weight(x, y, p) > 0.8 { for c in 0..<3 { body[c].append(Double(p[c]) / 255) } }
            }
        }
        guard body[0].count * 16 > width * height / 25 else { return self }
        let middles = body.map { $0.sorted()[$0.count / 2] }, pale = max(0.12, (middles.max()! - middles.min()!) / middles.max()!)
        // 밝기는 조금만 바꾸고 색은 충분히 바꾼다.
        let ratios = (0..<3).map { wanted[$0] / middles[$0] }, light = 0.114 * ratios[0] + 0.587 * ratios[1] + 0.299 * ratios[2]
        let gain = ratios.map { min(1.5, max(0.6, $0 / light)) * min(1.45, max(0.93, light)) }
        guard gain.contains(where: { abs($0 - 1) > 0.05 }) else { return self }
        for y in 0..<height {
            for x in 0..<width {
                let p = px + y * row + x * 4, w = weight(x, y, p, pale: pale)
                guard w > 0 else { continue }
                for c in 0..<3 {
                    // 밝은 곳이 하얗게 날아가지 않도록 흰색에 가까울수록 덜 올린다.
                    let v = Double(p[c]) / 255, k = 1 + (gain[c] - 1) * w, raised = k > 1 ? 1 - pow(1 - v, k * k) : v * k
                    p[c] = UInt8(min(255, max(0, (k > 1 ? min(v * k, max(v, raised)) : raised) * 255)))
                }
            }
        }
        return ctx.makeImage() ?? self
    }
}
