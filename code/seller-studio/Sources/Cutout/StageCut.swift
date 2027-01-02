import CoreGraphics

/// 배경을 지운 상품. 색 바탕에 크게 세우거나, 둘레에 설명을 놓는 구역에 쓴다.
enum StageCut {
    /// 깨끗하게 오려지는 등록 사진의 번호(1부터). 배경이 한 가지 색인 사진만 본다. 뜯긴 상품을 크게 보여 주지 않기 위해서다.
    static func able(_ photos: [CGImage]) -> [Int] {
        photos.prefix(6).enumerated().filter { isPlain($0.element) && image($0.element) != nil }.map { $0.offset + 1 }
    }

    /// 배경이 투명한 상품.
    static func image(_ photo: CGImage) -> CGImage? {
        guard let cut = ProductCut.alone(photo) else { return nil }
        let scale = min(1, 1200 / Double(max(cut.photo.width, cut.photo.height)))
        let width = Int(Double(cut.photo.width) * scale), height = Int(Double(cut.photo.height) * scale), area = CGRect(x: 0, y: 0, width: width, height: height)
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let gray = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        gray.draw(cut.mask, in: area)
        guard let mask = gray.makeImage() else { return nil }
        ctx.clip(to: area, mask: mask)
        ctx.draw(cut.photo, in: area)
        return ctx.makeImage()
    }

    /// 사진의 네 변이 거의 한 가지 색인지.
    private static func isPlain(_ photo: CGImage) -> Bool {
        let side = 40
        guard let ctx = makeContext(side, side) else { return false }
        ctx.draw(photo, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let px = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return false }
        let edge = (0..<side).flatMap { [($0, 0), ($0, side - 1), (0, $0), (side - 1, $0)] }
        return (0..<3).allSatisfy { c in
            let values = edge.map { Int(px[$0.1 * ctx.bytesPerRow + $0.0 * 4 + c]) }.sorted()
            return values[values.count * 95 / 100] - values[values.count * 5 / 100] < 26
        }
    }
}
