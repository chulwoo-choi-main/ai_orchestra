import AppKit

/// 상품 찾기, AI 없이 만들기.
func marketTests() {
    func found(_ url: String) -> FoundProduct { FoundProduct(name: "a", market: "", price: "", url: URL(string: url)!) }
    let merged = ProductSearch.merged(.init(products: [found("https://a.com/goods/12345")], linkOnly: [found("https://b.com/goods/777")]),
                                      .init(products: [found("https://www.a.com/goods/12345"), found("https://b.com/goods/777")], linkOnly: [found("https://c.com/goods/999")]))
    check("두 번 찾은 상품은 겹치지 않는다", merged.products.count == 2 && merged.linkOnly.count == 1)
    check("상품명 없이는 만들지 않는다", (try? CopyWriter.basicDetail(photos: [photo(words: nil)], info: ProductInfo())) == nil)
    check("정사각형 사진은 나눈 첫 화면에 쓰지 않는다", !CopyWriter.heroes(for: photo(words: nil).cropping(to: CGRect(x: 0, y: 500, width: 1080, height: 1080))!).contains("split"))
}
