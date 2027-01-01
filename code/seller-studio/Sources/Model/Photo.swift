import ImageIO
import CoreGraphics
import Foundation

// MARK: - 사진

struct Photo: Identifiable {
    let id = UUID()
    let digest: String
    let image: CGImage
    /// [제품 이미지 만들기]에서 AI로 만든 이미지.
    var isMade = false

    /// 사진이 아니거나 손상된 파일이면 nil.
    static func load(_ url: URL) -> Photo? { (try? Data(contentsOf: url)).flatMap(load) }

    static func load(_ data: Data) -> Photo? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0 else { return nil }
        // 촬영 방향을 반영해서 읽는다.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 2000,
        ]
        guard let raw = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              raw.width >= 50, raw.height >= 50,
              let flat = raw.resized(to: CGSize(width: raw.width, height: raw.height)) else { return nil }
        return Photo(digest: data.digest, image: flat)
    }
}
