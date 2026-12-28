import CryptoKit
import ImageIO
import CoreGraphics
import Foundation

// MARK: - 사진

struct Photo: Identifiable {
    let id = UUID()
    let url: URL
    let digest: String
    let image: CGImage

    static let maxCount = Settings.maxPhotos

    /// 사진이 아니거나 손상된 파일이면 nil.
    static func load(_ url: URL) -> Photo? {
        guard let data = try? Data(contentsOf: url),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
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
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        return Photo(url: url, digest: digest, image: flat)
    }
}
