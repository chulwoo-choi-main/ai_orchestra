import CoreGraphics
import Foundation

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
    /// 글자가 아래에 오는 구성을 위에 오는 구성으로 바꾼다. 글자가 인쇄된 상품을 화면 위쪽에 두면, 모델이 상품을 바닥까지 늘려 그려서 쓸 수 없다.
    mutating func putWordsOnTop()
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
