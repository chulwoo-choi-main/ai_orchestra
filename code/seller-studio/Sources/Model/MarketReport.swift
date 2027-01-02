import CoreGraphics
import Foundation

struct MarketReport: Codable {
    struct Product: Codable { var name: String; var market: String; var price: String; var appeal: String; var url: String }
    var products: [Product]
    var priceRange: String
    var sellingPoints: [String]
    var buyerQuestions: [String]
    var pageTips: [String]
    /// 유튜브에서 찾은 비슷한 상품의 영상과, 거기서 배울 점.
    struct Video: Codable { var title: String; var channel: String; var views: String; var hook: String; var flow: String; var url: String }
    var videos: [Video]?
    var videoTips: [String]?
    /// 이 상품 자체를 조사한 결과. 조사하지 않았으면 nil.
    var study: ProductStudy?

    /// 문구를 쓰는 AI에게 넘길 요약. 상품명과 링크는 빼서 남의 상표가 문구에 섞이지 않게 한다.
    var summary: String {
        """
        비슷한 상품들이 내세우는 점: \(sellingPoints.joined(separator: " / "))
        구매자가 궁금해하는 점: \(buyerQuestions.joined(separator: " / "))
        상세페이지에서 배울 점: \(pageTips.joined(separator: " / "))
        """ + ((videos ?? []).isEmpty ? "" : """

        비슷한 상품 영상이 관심을 끄는 방법: \((videos ?? []).map(\.hook).joined(separator: " / "))
        비슷한 상품 영상의 순서: \((videos ?? []).map(\.flow).filter { !$0.contains("확인 안 됨") }.joined(separator: " / "))
        영상 구성에서 배울 점: \((videoTips ?? []).joined(separator: " / "))
        """)
    }

    var fileText: String {
        let list = products.enumerated().map { "\($0.offset + 1). \($0.element.name)\n   판매처: \($0.element.market)\n   가격: \($0.element.price)\n   내세우는 점: \($0.element.appeal)\n   출처: \($0.element.url)" }
        func lines(_ items: [String]) -> String { items.map { "- \($0)" }.joined(separator: "\n") }
        return """
        비슷한 상품 비교
        AI가 웹에서 찾은 내용이에요. 가격과 내용은 바뀔 수 있으니 출처를 직접 확인해 주세요.

        \(list.joined(separator: "\n\n"))

        [가격대] \(priceRange)

        [비슷한 상품들이 내세우는 점]
        \(lines(sellingPoints))

        [구매자가 궁금해하는 점]
        \(lines(buyerQuestions))

        [상세페이지에서 배울 점]
        \(lines(pageTips))
        """ + ((videos ?? []).isEmpty ? "" : """


        [유튜브의 비슷한 상품 영상]
        AI가 영상을 직접 본 것이 아니라 제목, 설명, 검색 결과로 확인한 내용이에요.
        \((videos ?? []).enumerated().map { "\($0.offset + 1). \($0.element.title)\n   채널: \($0.element.channel)\n   조회수: \($0.element.views)\n   관심을 끄는 방법: \($0.element.hook)\n   순서: \($0.element.flow)\n   출처: \($0.element.url)" }.joined(separator: "\n\n"))

        [영상 구성에서 배울 점]
        \(lines(videoTips ?? []))
        """)
    }
}

/// 숏폼과 상세페이지가 함께 쓰는 비교 결과.
struct Prep {
    var key: String
    var market: MarketReport?
    /// 빠진 단계를 판매자에게 알리는 말.
    var notes: [String] = []
    var outOfQuota = false
}

extension ProductInfo {
    /// 상품을 조사해 확인한 사실을 더한 정보.
    func told(_ market: MarketReport?) -> ProductInfo {
        var info = self
        info.found = market?.study?.lines ?? []
        // 판매자가 그 항목의 숫자를 적었으면 그 숫자를 쓰면 된다.
        info.differ = (market?.study?.differ ?? []).filter { item in
            let name = item.split(separator: ":").first.map { String($0).trimmed } ?? item
            return !ownLines.contains { $0.contains(name) && $0.contains(#/[0-9]/#) }
        }
        return info
    }
}
