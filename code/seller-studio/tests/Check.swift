import AppKit

// 시험마다 함께 쓰는 도구.
var failures = 0
func check(_ name: String, _ ok: Bool) {
    print("\(ok ? "통과" : "실패"): \(name)")
    if !ok { failures += 1 }
}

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
