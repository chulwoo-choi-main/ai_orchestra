import AppKit
import ImageIO
import UniformTypeIdentifiers

extension CGImage {
    static func load(_ file: URL) -> CGImage? {
        CGImageSourceCreateWithURL(file as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    }

    /// 투명한 부분은 흰색으로 채운다.
    func resized(to size: CGSize) -> CGImage? {
        guard let ctx = makeContext(Int(size.width.rounded()), Int(size.height.rounded())) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: ctx.width, height: ctx.height)
        ctx.setFillColor(.white)
        ctx.fill(rect)
        ctx.interpolationQuality = .high
        ctx.draw(self, in: rect)
        return ctx.makeImage()
    }

    /// 가장자리가 바탕색으로 자연스럽게 이어지게 한다.
    /// CSS의 반투명 막은 이미지로 바꿀 때 검게 나오므로 사진에 직접 입힌다.
    func faded(into color: RGB, top: Bool) -> CGImage {
        guard let ctx = makeContext(width, height) else { return self }
        let h = CGFloat(height)
        ctx.draw(self, in: CGRect(x: 0, y: 0, width: width, height: height))
        let stops = [1, 0.75, 0].map { color.cg.copy(alpha: $0)! }
        guard let shade = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops as CFArray, locations: [0, 0.3, 1]) else { return self }
        ctx.drawLinearGradient(shade, start: CGPoint(x: 0, y: top ? h : 0), end: CGPoint(x: 0, y: top ? h * 0.82 : h * 0.18), options: [])
        return ctx.makeImage() ?? self
    }

    /// 긴 변을 이 크기에 맞춘다. 작으면 키운다.
    func scaled(maxSide: CGFloat) -> CGImage? {
        let scale = maxSide / CGFloat(max(width, height))
        return resized(to: CGSize(width: (CGFloat(width) * scale).rounded(), height: (CGFloat(height) * scale).rounded()))
    }

    func fitted(maxSide: CGFloat) -> CGImage? {
        let scale = min(1, maxSide / CGFloat(max(width, height)))
        return resized(to: CGSize(width: CGFloat(width) * scale, height: CGFloat(height) * scale))
    }

    /// 새로 그린 이미지라 촬영 위치 같은 부가 정보가 남지 않는다.
    func jpeg(quality: Double) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, self, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }
}

func makeContext(_ width: Int, _ height: Int) -> CGContext? {
    CGContext(data: nil, width: max(1, width), height: max(1, height), bitsPerComponent: 8, bytesPerRow: 0,
              space: CGColorSpace(name: CGColorSpace.sRGB)!,
              bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
}
