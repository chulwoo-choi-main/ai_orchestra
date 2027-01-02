import CoreGraphics
import Foundation

/// 사진에서 상품만 오려 낸 것. 사진과 가림판(상품인 곳이 흰 그림)의 크기가 같다.
/// 맥의 오려 내기 기능은 사람이 함께 찍힌 사진에서 사람을 골라 내고 상품은 뜯긴 채 남기곤 한다.
/// 그래서 여러 번 오려 보고, 사람을 빼고, 상품이 온전히 남은 것만 쓴다.
struct ProductCut {
    let photo: CGImage, mask: CGImage
    /// 얼마나 온전한지(0~1). 상품 자리에 얼마나 맞는지, 둘레가 얼마나 매끈한지, 속이 얼마나 찼는지를 곱한 값이다.
    let score: Double

    /// 왼쪽, 오른쪽, 위, 아래 가운데 상품 자리의 끝에 닿아 잘린 쪽. 옆에 있던 물건이 들어왔으면 여기서 반듯하게 잘려 있다.
    let ends: [Bool]

    /// 이보다 낮으면 뜯겼거나 일부가 빠진 것이다.
    static let enough = 0.72
    /// 불꽃 장식처럼 들쭉날쭉한 상품은 온전해도 낮게 나온다. 사진과 견주어 검사할 것은 이만큼만 되어도 보낸다.
    private static let worthAsking = 0.4

    /// `box`는 사진에서 상품이 있는 자리. 온전히 오려 낼 수 없으면 nil이다.
    init?(_ whole: CGImage, box: CGRect) {
        guard let best = Self.best(whole, box: box), best.score >= Self.enough else { return nil }
        self = best
    }

    /// 가장 온전하게 오린 것.
    private static func best(_ whole: CGImage, box: CGRect) -> ProductCut? {
        let person = CutFinder.person(whole)
        var best: ProductCut?
        // 둘레를 넓게도 좁게도 보아야 잘 오려진다. 좁게 자르면 사람이 덜 들어와 상품이 주인공이 된다.
        // 흰 바탕 사진은 바탕색을 따라 오리는 것이 가장 정확하다. 맥의 기능은 흰 상자를 흰 바탕과 헷갈려 뜯어 놓는다.
        let plain = [14, 7, 3].lazy.map { limit in cut(whole, box: box, margin: 0.06, person: person) { CutFinder.apart($0, limit: limit) } }
        let found = [nil, 0.04, 0.12, 0.3].lazy.map { margin in cut(whole, box: box, margin: margin, person: person, by: CutFinder.foreground) }
        for cut in [AnySequence(plain), AnySequence(found)].lazy.joined() {
            guard let cut, cut.score > best?.score ?? 0 else { continue }
            best = cut
            if cut.score > 0.93 { break }
        }
        CommandLog.note("[오려 내기] 온전한 정도 \(String(format: "%.2f", best?.score ?? 0))")
        return best.flatMap { min($0.photo.width, $0.photo.height) >= 40 ? $0 : nil }
    }

    init(photo: CGImage, mask: CGImage, score: Double, ends: [Bool] = []) { (self.photo, self.mask, self.score, self.ends) = (photo, mask, score, ends) }

    /// 상품만 찍힌 사진에서 자리를 스스로 찾아 오린다. 사람이 있거나 조금이라도 뜯겼으면 nil이다.
    static func alone(_ whole: CGImage) -> ProductCut? {
        guard CutFinder.person(whole) == nil, let found = CutFinder.foreground(whole) else { return nil }
        var grid = CutGrid(width: whole.width, height: whole.height)
        grid.add(found, at: CGRect(x: 0, y: 0, width: whole.width, height: whole.height))
        grid.keepPieces()
        guard let extent = grid.extent else { return nil }
        let w = CGFloat(whole.width), h = CGFloat(whole.height)
        // 화면 끝에 닿았으면 잘린 상품이다.
        guard extent.minX > w * 0.01, extent.minY > h * 0.01, extent.maxX < w * 0.99, extent.maxY < h * 0.99, !hasMore(whole, outside: extent.insetBy(dx: -w * 0.02, dy: -h * 0.02)) else { return nil }
        let box = CGRect(x: extent.minX / w, y: extent.minY / h, width: extent.width / w, height: extent.height / h)
        let best = [0.12, 0.3].compactMap { cut(whole, box: box, margin: $0, person: nil, by: CutFinder.foreground) }.max { $0.score < $1.score }
        CommandLog.note("[상품만 오리기] 온전한 정도 \(String(format: "%.2f", best?.score ?? 0))")
        return best.flatMap { $0.score >= 0.8 && !$0.fades(into: whole) && max($0.photo.width, $0.photo.height) >= 300 ? $0 : nil }
    }

    /// 둘레의 색이 사진의 바탕과 비슷한 곳이 많은지. 흰 바탕의 흰 상자처럼 경계가 흐리면 가장자리가 뜯긴다.
    private func fades(into whole: CGImage) -> Bool {
        let scale = min(1, 500 / Double(max(photo.width, photo.height))), w = max(4, Int(Double(photo.width) * scale)), h = max(4, Int(Double(photo.height) * scale))
        func pixels(_ image: CGImage, _ w: Int, _ h: Int) -> [[Int]]? {
            guard let ctx = makeContext(w, h) else { return nil }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            guard let px = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
            return (0..<w * h).map { i in (0..<3).map { Int(px[i / w * ctx.bytesPerRow + i % w * 4 + $0]) } }
        }
        guard let back = pixels(whole, 60, 60), let colors = pixels(photo, w, h), let cover = pixels(mask, w, h) else { return true }
        let rim = (0..<60).flatMap { [back[$0], back[59 * 60 + $0]] }, ground = (0..<3).map { c in rim.map { $0[c] }.sorted()[rim.count / 2] }
        var edge = 0, near = 0
        for y in 3..<h - 3 { for x in 3..<w - 3 where cover[y * w + x][0] > 127 && [-3, 3, -3 * w, 3 * w].contains(where: { cover[y * w + x + $0][0] < 128 }) {
            edge += 1
            if zip(colors[y * w + x], ground).allSatisfy({ abs($0 - $1) < 22 }) { near += 1 }
        } }
        CommandLog.note("[상품만 오리기] 바탕에 묻힌 둘레 \(edge == 0 ? 100 : near * 100 / edge)%")
        return near * 100 > edge * 6
    }

    /// 오려 낸 자리 밖에도 바탕과 뚜렷이 다른 것이 있는지. 키링의 줄처럼 가는 부분은 자주 빠진다.
    private static func hasMore(_ image: CGImage, outside box: CGRect) -> Bool {
        let scale = 400 / Double(max(image.width, image.height)), w = max(1, Int(Double(image.width) * scale)), h = max(1, Int(Double(image.height) * scale))
        guard let ctx = makeContext(w, h) else { return true }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let px = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return true }
        func color(_ x: Int, _ y: Int) -> [Int] { (0..<3).map { Int(px[y * ctx.bytesPerRow + x * 4 + $0]) } }
        let rim = (0..<w).flatMap { [color($0, 0), color($0, h - 1)] }, ground = (0..<3).map { c in rim.map { $0[c] }.sorted()[rim.count / 2] }
        var count = 0
        for y in 0..<h { for x in 0..<w where !box.contains(CGPoint(x: Double(x) / scale, y: Double(y) / scale)) && zip(color(x, y), ground).contains(where: { abs($0 - $1) > 55 }) { count += 1 } }
        return count > 12
    }

    private static func cut(_ whole: CGImage, box: CGRect, margin: Double?, person: CGImage?, by find: (CGImage) -> CGImage?) -> ProductCut? {
        let full = CGRect(x: 0, y: 0, width: whole.width, height: whole.height), place = box.place(in: whole)
        func around(_ margin: Double) -> CGRect { let pad = max(place.width, place.height) * margin; return place.insetBy(dx: -pad, dy: -pad).intersection(full).integral }
        let view = margin.map(around) ?? full, area = around(0.04)
        guard let near = whole.cropping(to: view), let found = find(near), let photo = whole.cropping(to: area) else { return nil }
        var grid = CutGrid(width: Int(area.width), height: Int(area.height))
        grid.add(found, at: CGRect(x: view.minX - area.minX, y: view.minY - area.minY, width: view.width, height: view.height))
        if let person { grid.remove(person, at: CGRect(x: -area.minX, y: -area.minY, width: full.width, height: full.height)) }
        grid.keepPieces()
        grid.fillHoles()
        guard let extent = grid.extent else { return nil }
        // AI가 알려 준 자리와 견준다. 일부만 남았으면 겹치는 넓이가 작다.
        let aim = place.offsetBy(dx: -area.minX, dy: -area.minY), shared = extent.intersection(aim)
        let fit = shared.isNull ? 0 : shared.width * shared.height / max(1, aim.width * aim.height)
        guard let mask = grid.image?.cropping(to: extent), let cut = photo.cropping(to: extent) else { return nil }
        let ends = [extent.minX <= 1, extent.maxX >= area.width - 1, extent.minY <= 1, extent.maxY >= area.height - 1]
        return ProductCut(photo: cut, mask: mask, score: min(1, Double(fit) * 1.06) * grid.smoothness * grid.fullness, ends: ends)
    }

    // MARK: 함께 오려진 것 지우기

    /// 가장 온전하게 오린 것과, 거기서 잘못 딸려 온 것으로 보이는 곳을 지운 것들. 상품의 일부를 지웠을 수도 있으므로 어느 것이 맞는지는 `CutCheck`가 사진과 견주어 고른다.
    static func choices(_ whole: CGImage, box: CGRect) -> [ProductCut] {
        guard let cut = best(whole, box: box), cut.score >= worthAsking else { return [] }
        let smooth = cut.withoutGaps(nearby: false), nearby = cut.withoutGaps(nearby: true)
        var made = [cut]
        for one in [smooth, nearby, cut.withoutScraps(), smooth?.withoutScraps(), nearby?.withoutScraps()].compactMap(\.self) where !made.contains(where: one.isAlmost) { made.append(one) }
        return made
    }

    /// 눈으로 구별할 수 없을 만큼 같은지.
    private func isAlmost(_ other: ProductCut) -> Bool {
        func cells(_ cut: ProductCut) -> Int {
            var grid = CutGrid(width: cut.mask.width, height: cut.mask.height)
            grid.add(cut.mask, at: CGRect(x: 0, y: 0, width: cut.mask.width, height: cut.mask.height))
            return grid.count
        }
        let a = cells(self), b = cells(other)
        return abs(mask.width - other.mask.width) < 4 && abs(mask.height - other.mask.height) < 4 && abs(a - b) * 400 < max(a, b)
    }

    // MARK: 바닥에 놓기

    /// 따로 떨어진 조각(상자와 알약 판)이 높이가 다르게 찍혔으면, 나란히 같은 바닥에 놓는다. 그대로 탁자에 얹으면 하나가 공중에 뜬다.
    func grounded() -> ProductCut {
        var grid = CutGrid(width: mask.width, height: mask.height)
        grid.add(mask, at: CGRect(x: 0, y: 0, width: mask.width, height: mask.height))
        let pieces = grid.pieces(atLeast: 0.01).sorted { $0.rect.midX < $1.rect.midX }
        let low = pieces.map(\.rect.maxY).max() ?? 0
        guard (2...5).contains(pieces.count), pieces.contains(where: { low - $0.rect.maxY > max($0.rect.height, CGFloat(mask.height) * 0.3) * 0.12 }) else { return self }
        let gap = CGFloat(mask.width) * 0.05, width = pieces.reduce(0) { $0 + $1.rect.width } + gap * CGFloat(pieces.count - 1), height = pieces.map(\.rect.height).max()!
        func lay(_ image: (CutGrid.Piece) -> CGImage?) -> CGImage? {
            guard let ctx = makeContext(Int(width), Int(height)) else { return nil }
            ctx.setFillColor(CGColor(gray: 0, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            var x: CGFloat = 0
            for piece in pieces {
                if let image = image(piece) { ctx.draw(image, in: CGRect(x: x, y: 0, width: piece.rect.width, height: piece.rect.height)) }
                x += piece.rect.width + gap
            }
            return ctx.makeImage()
        }
        guard let photo = lay({ self.photo.cropping(to: $0.rect) }), let mask = lay({ grid.image(of: $0)?.cropping(to: $0.rect) }) else { return self }
        return ProductCut(photo: photo, mask: mask, score: score)
    }


}
