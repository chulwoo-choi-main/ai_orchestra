import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// 상품 페이지에서 받은 이미지 하나. 원본 파일을 그대로 들고 있다.
struct ShopImage: Identifiable, @unchecked Sendable {
    let id = UUID()
    let data: Data, type: UTType, width: Int, height: Int, preview: CGImage, digest: String

    /// 내려받을 파일. 쇼핑몰에 다시 올릴 수 있게 WebP 같은 형식은 JPG로 바꾼다.
    var file: (data: Data, ext: String)? {
        if type == .jpeg { return (data, "jpg") }
        if type == .png { return (data, "png") }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return image.jpeg(quality: 0.95).map { ($0, "jpg") }
    }
}

/// 상품 페이지의 이미지 받기.
extension ShopPage {
    /// 이미지는 옮겨 간 주소도 열어도 되는 곳일 때만 따라간다.
    private final class Guarded: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? {
            request.url.map { ShopPage.isPublic($0) && !ShopPage.isLinkOnly($0) } == true ? request : nil
        }
    }

    /// 작은 그림과 똑같은 그림을 빼고 받는다. 받지 못한 것은 건너뛴다.
    static func pictures(_ links: [URL], limit: Int, least: Int = 400) async -> [ShopImage] {
        var made: [Int: ShopImage] = [:]
        await withTaskGroup(of: (Int, ShopImage?).self) { group in
            var next = 0
            func more() { if next < min(links.count, limit * 3) { let i = next; next += 1; group.addTask { (i, await picture(links[i], least: least)) } } }
            for _ in 0..<6 { more() }
            for await (i, image) in group { made[i] = image; if made.count < limit { more() } }
        }
        // 크기만 다른 같은 사진은 큰 것만 남긴다.
        var kept: [(image: ShopImage, tone: [Int])] = []
        for image in made.sorted(by: { $0.key < $1.key }).map(\.value) {
            let tone = tones(image.preview)
            if let same = kept.firstIndex(where: { near($0.tone, tone) }) {
                if image.width > kept[same].image.width { kept[same] = (image, tone) }
            } else { kept.append((image, tone)) }
        }
        return Array(kept.map(\.image).prefix(limit))
    }

    /// 16x16으로 줄인 색. 색만 다른 상품은 다른 사진으로 본다.
    private static func tones(_ image: CGImage) -> [Int] {
        guard let context = makeContext(16, 16) else { return [] }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: 16, height: 16))
        guard let data = context.data else { return [] }
        let px = data.assumingMemoryBound(to: UInt8.self), row = context.bytesPerRow
        return (0..<16).flatMap { y in (0..<16).flatMap { x in (0..<3).map { Int(px[y * row + x * 4 + $0]) } } }
    }
    private static func near(_ a: [Int], _ b: [Int]) -> Bool {
        !a.isEmpty && a.count == b.count && zip(a, b).reduce(0) { $0 + abs($1.0 - $1.1) } < a.count * 4
    }

    static func pictureData(_ link: URL) async -> Data? {
        let url = secure(link)
        guard isPublic(url), !isLinkOnly(url), let (data, response) = try? await session.data(from: url, delegate: Guarded()), (response as? HTTPURLResponse)?.statusCode == 200, data.count < 25_000_000,
              let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0 else { return nil }
        return data
    }

    static func picture(_ url: URL, least: Int) async -> ShopImage? {
        guard let data = await pictureData(url),
              let source = CGImageSourceCreateWithData(data as CFData, nil), let type = CGImageSourceGetType(source).flatMap({ UTType($0 as String) }),
              let size = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any], let w = size[kCGImagePropertyPixelWidth] as? Int, let h = size[kCGImagePropertyPixelHeight] as? Int,
              min(w, h) >= least,
              // 세로로 긴 그림은 글이 섞인 상세 설명이다.
              max(w, h) <= min(w, h) * 2,
              let small = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 480] as CFDictionary) else { return nil }
        return ShopImage(data: data, type: type, width: w, height: h, preview: small, digest: data.digest)
    }
}
