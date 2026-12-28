import CoreGraphics
import Foundation

/// 등록한 사진에서 가까이 보여 줄 부분. `box`는 왼쪽 위가 0, 오른쪽 아래가 1이다.
struct PhotoPart: Codable, Hashable, Sendable {
    var photo: Int; var box: CGRect

    /// 같은 가운데를 두고 더 가까이.
    var closer: PhotoPart { PhotoPart(photo: photo, box: box.insetBy(dx: box.width * 0.15, dy: box.height * 0.15)) }

    /// 등록한 사진에서 이 부분을 그대로 잘라 낸다. 늘리면 흐려질 만큼 작으면 nil.
    func cut(from photos: [CGImage], ratio: CGFloat) -> CGImage? {
        guard photos.indices.contains(photo) else { return nil }
        let image = photos[photo], w = CGFloat(image.width), h = CGFloat(image.height)
        var rect = CGRect(x: box.minX * w, y: box.minY * h, width: box.width * w, height: box.height * h)
        if rect.width / rect.height > ratio { rect = rect.insetBy(dx: (rect.width - rect.height * ratio) / 2, dy: 0) } else { rect = rect.insetBy(dx: 0, dy: (rect.height - rect.width / ratio) / 2) }
        return min(rect.width, rect.height) >= 400 ? image.cropping(to: rect.integral) : nil
    }
}

/// 새로 만들 이미지 하나. `text`는 함께 보일 설명, `space`는 글자 자리를 위한 구도.
/// `small`은 페이지에 작게 놓이는 이미지, `fixed`는 참고영상의 구도를 지켜야 하는 이미지.
struct Shot { let key: String; let scene: String; let text: String; let ratio: CGFloat; let space: String; var small = false; var fixed = false; var part: PhotoPart?; var action: Action? }

/// 상품을 실제로 쓰거나 먹는 모습.
enum Action: String, Codable, Sendable { case use, eat }

/// 숏폼과 상세페이지 문구가 함께 갖춘 것.
protocol SellingCopy: Sendable {
    var productName: String { get }
    var concept: String { get }
    var productEnglish: String? { get }
    var shots: [Shot] { get }
    var checkItems: [String] { get set }
    /// 등록한 사진을 정해진 자리에 놓는다.
    func placed(_ photos: [Asset]) -> [String: Asset]
    func checked(info: ProductInfo, photos: [CGImage]) async throws -> Self
    mutating func rewrite(_ f: (_ kind: String, _ text: String) -> String)
}

extension SellingCopy {
    /// 겹치는 것을 뺀 모든 판매 문구.
    var lines: [(kind: String, text: String)] {
        var copy = self, lines: [(kind: String, text: String)] = []
        copy.rewrite { kind, text in
            if !text.trimmed.isEmpty, !lines.contains(where: { $0.text == text.trimmed }) { lines.append((kind, text.trimmed)) }
            return text
        }
        return lines
    }
}

extension ShortsCopy: SellingCopy {
    var concept: String { design.concept }
    func checked(info: ProductInfo, photos: [CGImage]) async throws -> ShortsCopy { try await CopyWriter.checked(self, info: info, photos: photos) }
}

extension DetailCopy: SellingCopy {
    var concept: String { design.concept }
    func checked(info: ProductInfo, photos: [CGImage]) async throws -> DetailCopy { try await CopyWriter.checked(self, info: info, photos: photos) }
}
