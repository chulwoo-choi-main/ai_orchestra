import AppKit

// 전에 생긴 오류가 다시 생기지 않는지 확인한다. ./test.sh로 실행한다. AI와 이미지 모델은 쓰지 않는다.
var failures = 0
func check(_ name: String, _ ok: Bool) {
    print("\(ok ? "통과" : "실패"): \(name)")
    if !ok { failures += 1 }
}

// MARK: 상세페이지의 큰 글자가 폭을 넘지 않는지

/// CSS(.spotlight .big)와 같은 굵기와 글자 간격으로 잰 폭. 숫자가 있으면 나머지 글자는 0.46배다.
func drawnWidth(_ text: String, _ size: CGFloat) -> CGFloat {
    let hasNumber = text.contains { $0.isNumber }
    return text.reduce(0) { sum, letter in
        let small = hasNumber && !letter.isNumber && !",.~".contains(letter), own = small ? size * 0.46 : size
        let font = NSFont(name: "Pretendard-Black", size: own) ?? .systemFont(ofSize: own, weight: .black)
        return sum + (String(letter) as NSString).size(withAttributes: [.font: font]).width - own * (small ? 0.03 : 0.05)
    }
}
for width in [860, 780] {
    for text in ["인삼명장", "국산", "저온추출공법", "풍기 인삼 명장", "HACCP", "WMWMWM", "1,800mg", "100%", "1986년부터", "36시간", "0kcal"] {
        let size = DetailSections.bigSize(text, width: width)
        // 84px보다 작으면 여러 줄로 쓰므로 넘치지 않는다.
        check("큰 글자 \(text) (\(width)px 페이지, \(size)px)", size < 84 || drawnWidth(text, CGFloat(size)) <= CGFloat(width - 120))
    }
}

// MARK: 상품을 오릴 때 배경과 옆 물건이 딸려 오지 않는지

/// 파란 바탕(위가 밝고 아래가 어두움)에 `draw`로 그린 사진. 왼쪽 아래가 0이다.
func scene(_ draw: (CGContext) -> Void) -> CGImage {
    let ctx = makeContext(600, 600)!
    for y in 0..<600 {
        ctx.setFillColor(CGColor(red: 0.1, green: 0.25, blue: 0.5 + Double(y) / 600 * 0.08, alpha: 1))
        ctx.fill(CGRect(x: 0, y: y, width: 600, height: 1))
    }
    draw(ctx)
    return ctx.makeImage()!
}
/// 오린 후보마다, 정한 곳이 연두색 바탕으로 비어 있는지. `at`은 오린 상품의 왼쪽 위가 0, 오른쪽 아래가 1이다.
func isOpen(_ cut: PrintedProduct, at: CGPoint) -> Bool {
    let image = cut.sample()!, edge = Double(max(image.width, image.height)) / 14, ctx = makeContext(1, 1)!
    let x = edge + at.x * (Double(image.width) - edge * 2), y = edge + at.y * (Double(image.height) - edge * 2)
    ctx.draw(image.cropping(to: CGRect(x: Int(x), y: Int(y), width: 1, height: 1))!, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    let px = ctx.data!.assumingMemoryBound(to: UInt8.self)
    return px[1] > 200 && px[0] < 190 && px[2] < 190
}
let red = CGColor(red: 0.8, green: 0.1, blue: 0.1, alpha: 1), place = CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)
// 작은 구멍은 글자가 뚫린 것으로 보고 메우므로, 불꽃 장식 사이로 보이던 배경이 그대로 남곤 했다.
let ring = PrintedProduct.choices(scene { $0.setFillColor(red); $0.fillEllipse(in: CGRect(x: 150, y: 150, width: 300, height: 300)); $0.setFillColor(CGColor(red: 0.1, green: 0.25, blue: 0.54, alpha: 1)); $0.fillEllipse(in: CGRect(x: 280, y: 280, width: 40, height: 40)) }, box: place)
check("상품의 뚫린 틈에 남은 배경을 지운 후보가 있다", ring.contains { isOpen($0, at: CGPoint(x: 0.5, y: 0.5)) && !isOpen($0, at: CGPoint(x: 0.5, y: 0.2)) })
let box = CGRect(x: 150, y: 150, width: 300, height: 300)
let beside = PrintedProduct.choices(scene { $0.setFillColor(.black); $0.fill(CGRect(x: 440, y: 200, width: 90, height: 80)); $0.setFillColor(red); $0.fill(box) }, box: place)
check("상자 옆에 잘려 붙은 물건을 지운 후보가 있다", beside.contains { $0.side <= 302 })
let handle = PrintedProduct.choices(scene { $0.setFillColor(red); $0.fill(CGRect(x: 150, y: 150, width: 270, height: 300)); $0.fill(CGRect(x: 410, y: 250, width: 40, height: 90)) }, box: place)
check("상품에 본래 튀어나온 곳은 지우지 않는다", !handle.isEmpty && handle.allSatisfy { !isOpen($0, at: CGPoint(x: 0.96, y: 0.5)) })

// MARK: 숏폼 자막이 사진에 적힌 글자를 가리지 않는지

/// 가운데 아래에 상품이 있고, `words`가 있으면 위쪽에 글이 적힌 세로 사진.
func photo(words: String?) -> CGImage {
    let ctx = makeContext(1080, 1920)!
    ctx.setFillColor(.white)
    ctx.fill(CGRect(x: 0, y: 0, width: 1080, height: 1920))
    ctx.setFillColor(CGColor(red: 0.2, green: 0.6, blue: 0.2, alpha: 1))
    ctx.fill(CGRect(x: 340, y: 300, width: 400, height: 700))
    if let words {
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        (words as NSString).draw(at: CGPoint(x: 120, y: 1300), withAttributes: [.font: NSFont.systemFont(ofSize: 84, weight: .bold), .foregroundColor: NSColor.black])
        NSGraphicsContext.current = nil
    }
    return ctx.makeImage()!
}
/// 이 사진으로 만든 첫 장면이 화면을 가득 채우는지.
func fills(_ image: CGImage, staged: Bool = false) -> Bool {
    let copy = ShortsCopy(productName: "시험", design: .init(concept: "", background: "#FFFFFF", accent: "#336633", pop: "#DD2277", type: "impact", shape: "soft", motion: "bold"),
                          scenes: [], youtubeTitle: "", youtubeDescription: "", instagramCaption: "", hashtags: [], checkItems: [])
    let scene = ShortsCopy.Scene(layout: "full", label: "", caption: "콜라겐도 *한 번에*", narration: "", visual: "")
    return ShortsRenderer.SceneBuilder(scene: scene, productName: "시험", assets: [Asset(image: image, staged: staged)], index: 0, isLast: false, look: .init(copy), start: 0, duration: 3).build().frame.height == ShortsRenderer.H
}
check("글자가 없는 사진은 화면을 채운다", fills(photo(words: nil)))
check("새로 그린 이미지는 그대로 화면을 채운다", fills(photo(words: "글루타치온도 챙기고 싶어요"), staged: true))
check("자막 자리에 글자가 있는 사진은 자막과 따로 놓는다", !fills(photo(words: "글루타치온도 챙기고 싶어요")))

// MARK: 상품 찾기, AI 없이 만들기

func found(_ url: String) -> FoundProduct { FoundProduct(name: "a", market: "", price: "", url: URL(string: url)!) }
let merged = ProductSearch.merged(.init(products: [found("https://a.com/goods/12345")], linkOnly: [found("https://b.com/goods/777")]),
                                  .init(products: [found("https://www.a.com/goods/12345"), found("https://b.com/goods/777")], linkOnly: [found("https://c.com/goods/999")]))
check("두 번 찾은 상품은 겹치지 않는다", merged.products.count == 2 && merged.linkOnly.count == 1)
check("상품명 없이는 만들지 않는다", (try? CopyWriter.basicDetail(photos: [photo(words: nil)], info: ProductInfo())) == nil)
check("정사각형 사진은 나눈 첫 화면에 쓰지 않는다", !CopyWriter.heroes(for: photo(words: nil).cropping(to: CGRect(x: 0, y: 500, width: 1080, height: 1080))!).contains("split"))

print(failures == 0 ? "모두 통과" : "\(failures)개 실패")
exit(failures == 0 ? 0 : 1)
