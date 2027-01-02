import CoreGraphics

/// 상품과 함께 잘못 오려진 것을 지운다.
extension ProductCut {
    /// 상품 틈에 남은 옛 배경을 지운 것. 배경이 서서히 변하는 색이면, 상품 둘레의 배경에서 틈의 색을 미루어 알 수 있다. 지울 것이 없으면 nil이다.
    /// `nearby`면 가까운 배경의 색을 그대로 따르고, 아니면 배경 전체의 색 변화를 하나로 이어 미루어 본다. 한쪽만 어두운 배경은 앞의 것이, 상품에 넓게 가린 배경은 뒤의 것이 잘 맞는다.
    func withoutGaps(nearby: Bool) -> ProductCut? {
        let w = mask.width, h = mask.height
        var grid = CutGrid(width: w, height: h)
        grid.add(mask, at: CGRect(x: 0, y: 0, width: w, height: h))
        guard let ctx = makeContext(w, h) else { return nil }
        ctx.draw(photo, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let px = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let row = ctx.bytesPerRow, solid = (0..<w * h).count(where: grid.isSolid)
        func color(_ x: Int, _ y: Int, _ c: Int) -> Double { Double(px[y * row + x * 4 + c]) }
        // 상품에 바로 붙은 곳은 그림자와 번진 색이 섞여 있어 뺀다.
        let step = max(2, max(w, h) / 200), gap = 5
        var around: [(x: Int, y: Int)] = []
        for y in stride(from: gap, to: h - gap, by: step) { for x in stride(from: gap, to: w - gap, by: step) where ![(0, 0), (-gap, 0), (gap, 0), (0, -gap), (0, gap)].contains(where: { grid.isSolid((y + $0.1) * w + x + $0.0) }) { around.append((x, y)) } }
        guard around.count > 200 else { return nil }
        let samples = around.map { (x: Double($0.x) / Double(w), y: Double($0.y) / Double(h), color: [color($0.x, $0.y, 0), color($0.x, $0.y, 1), color($0.x, $0.y, 2)]) }
        guard let guess = nearby ? BackdropGuess.nearby(samples) : BackdropGuess.smooth(samples) else { return nil }
        /// 이 자리에 있었을 배경색과, 그 색이 사진의 색과 다른 정도.
        func ground(_ x: Int, _ y: Int) -> [Double] { guess(Double(x) / Double(w), Double(y) / Double(h)) }
        func miss(_ x: Int, _ y: Int, _ back: [Double]) -> Double { (0..<3).map { abs(back[$0] - color(x, y, $0)) }.max()! }
        // 무늬가 많은 배경은 미루어 알 수 없다.
        guard around.count(where: { miss($0.x, $0.y, ground($0.x, $0.y)) < 24 }) * 10 > around.count * 7 else { return nil }
        var inside = CutGrid(width: w, height: h)
        // 배경이 어두우면 검은 옷이나 그늘과 색이 가까우므로 더 좁게 본다.
        inside.mark { i in
            guard grid.isSolid(i) else { return false }
            let back = ground(i % w, i / w)
            return miss(i % w, i / w, back) < 15 + back.max()! * 0.08
        }
        let holes = inside.pieces(atLeast: 0).filter { $0.cells.count * 2500 > solid }
        guard !holes.isEmpty else { return nil }
        var gone = Set<Int>()
        // 틈의 가장자리에는 배경색이 번져 있으므로 조금 넓게 지운다.
        let reach = max(2, max(w, h) / 250)
        for hole in holes { for i in hole.cells { for dy in -reach...reach { for dx in -reach...reach { let x = i % w + dx, y = i / w + dy; if x >= 0, x < w, y >= 0, y < h { gone.insert(y * w + x) } } } } }
        CommandLog.note("[오려 내기] 상품 틈에 남은 배경 \(holes.count)곳")
        return erased(grid, gone)
    }

    /// 옆에 있던 물건의 조각을 지운 것. 따로 떨어진 작은 조각과, 상자처럼 곧은 옆면 밖으로 튀어나온 곳이 조각이다. 지울 것이 없으면 nil이다.
    func withoutScraps() -> ProductCut? {
        let w = mask.width, h = mask.height
        var grid = CutGrid(width: w, height: h)
        grid.add(mask, at: CGRect(x: 0, y: 0, width: w, height: h))
        let pieces = grid.pieces(atLeast: 0), largest = pieces.map(\.cells.count).max() ?? 0
        var gone = Set(pieces.filter { $0.cells.count * 10 < largest }.flatMap(\.cells))
        func isSolid(_ i: Int) -> Bool { grid.isSolid(i) && !gone.contains(i) }
        // 옆에 있던 물건은 상품 자리의 끝까지 이어져 있으므로, 끝에서 잘린 쪽만 본다. 봉지의 넓은 끝단처럼 상품이 본래 튀어나온 곳은 남는다.
        for (isSide, isFar) in zip([(true, false), (true, true), (false, false), (false, true)], ends).filter(\.1).map(\.0) {
            let lines = isSide ? h : w, depth = isSide ? w : h
            func cell(_ line: Int, _ d: Int) -> Int { let at = isFar ? depth - 1 - d : d; return isSide ? line * w + at : at * w + line }
            let ends = (0..<lines).compactMap { line in (0..<depth).first { isSolid(cell(line, $0)) }.map { (line: line, depth: $0) } }
            guard ends.count > 40, let edge = Self.edge(ends.map { (Double($0.line), Double($0.depth)) }, slack: max(1.5, Double(depth) * 0.008)) else { continue }
            let least = max(3, Double(depth) * 0.012)
            let out = ends.filter { edge.a * Double($0.line) + edge.b - Double($0.depth) > least }
            // 절반 가까이 튀어나왔으면 그쪽이 상품의 옆면이다.
            guard out.count * 10 < ends.count * 4 else { continue }
            for end in out { for d in end.depth..<min(depth, Int((edge.a * Double(end.line) + edge.b).rounded())) { gone.insert(cell(end.line, d)) } }
        }
        gone = gone.filter { grid.isSolid($0) }
        guard gone.count * 3000 > largest else { return nil }
        CommandLog.note("[오려 내기] 상품 밖으로 튀어나온 곳 \(gone.count * 1000 / max(1, largest))/1000")
        return erased(grid, gone)
    }

    /// 점의 절반 넘게 지나가는 곧은 선. 없으면 nil이다. 조각이 붙은 쪽에 끌려가지 않게, 두 점씩 이어 보고 가장 많이 맞는 선을 고른다.
    private static func edge(_ points: [(Double, Double)], slack: Double) -> (a: Double, b: Double)? {
        let some = stride(from: 0, to: points.count, by: max(1, points.count / 60)).map { points[$0] }
        var best: (a: Double, b: Double, count: Int)?
        for (i, p) in some.enumerated() { for q in some.dropFirst(i + 1) where q.0 - p.0 > points.last!.0 * 0.2 {
            let a = (q.1 - p.1) / (q.0 - p.0), b = p.1 - a * p.0
            // 상자를 조금 비스듬히 찍은 정도까지만 옆면으로 본다.
            guard abs(a) < 0.35 else { continue }
            let count = some.count(where: { abs(a * $0.0 + b - $0.1) <= slack })
            if count > best?.count ?? 0 { best = (a, b, count) }
        } }
        return best.flatMap { $0.count * 2 > some.count ? ($0.a, $0.b) : nil }
    }

    /// 이 칸들을 지우고 남은 자리만큼 다시 자른 것. 남는 것이 없으면 nil이다.
    private func erased(_ grid: CutGrid, _ gone: Set<Int>) -> ProductCut? {
        var grid = grid
        grid.erase(gone)
        grid.keepPieces()
        guard let extent = grid.extent, let mask = grid.image?.cropping(to: extent), let photo = photo.cropping(to: extent) else { return nil }
        return ProductCut(photo: photo, mask: mask, score: score, ends: ends)
    }
}
