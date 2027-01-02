import AppKit

/// 상품을 오릴 때 배경과 옆 물건이 딸려 오지 않는지.
func cutTests() {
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
}
