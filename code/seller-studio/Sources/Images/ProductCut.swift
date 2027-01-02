import CoreImage
import Vision

/// 사진에서 상품만 오려 낸 것. 사진과 가림판(상품인 곳이 흰 그림)의 크기가 같다.
/// 맥의 오려 내기 기능은 사람이 함께 찍힌 사진에서 사람을 골라 내고 상품은 뜯긴 채 남기곤 한다.
/// 그래서 여러 번 오려 보고, 사람을 빼고, 상품이 온전히 남은 것만 쓴다.
struct ProductCut {
    let photo: CGImage, mask: CGImage
    /// 얼마나 온전한지(0~1). 상품 자리에 얼마나 맞는지, 둘레가 얼마나 매끈한지, 속이 얼마나 찼는지를 곱한 값이다.
    let score: Double

    /// 이보다 낮으면 뜯겼거나 일부가 빠진 것이다.
    private static let enough = 0.72

    /// `box`는 사진에서 상품이 있는 자리. 온전히 오려 낼 수 없으면 nil이다.
    init?(_ whole: CGImage, box: CGRect) {
        let person = Self.person(whole)
        var best: ProductCut?
        // 둘레를 넓게도 좁게도 보아야 잘 오려진다. 좁게 자르면 사람이 덜 들어와 상품이 주인공이 된다.
        // 흰 바탕 사진은 바탕색을 따라 오리는 것이 가장 정확하다. 맥의 기능은 흰 상자를 흰 바탕과 헷갈려 뜯어 놓는다.
        let plain = [14, 7, 3].lazy.map { limit in Self.cut(whole, box: box, margin: 0.06, person: person) { Self.apart($0, limit: limit) } }
        let found = [nil, 0.04, 0.12, 0.3].lazy.map { margin in Self.cut(whole, box: box, margin: margin, person: person, by: Self.foreground) }
        for cut in [AnySequence(plain), AnySequence(found)].lazy.joined() {
            guard let cut, cut.score > best?.score ?? 0 else { continue }
            best = cut
            if cut.score > 0.93 { break }
        }
        CommandLog.note("[오려 내기] 온전한 정도 \(String(format: "%.2f", best?.score ?? 0))")
        guard let best, best.score >= Self.enough, min(best.photo.width, best.photo.height) >= 40 else { return nil }
        self = best
    }

    private init(photo: CGImage, mask: CGImage, score: Double) { (self.photo, self.mask, self.score) = (photo, mask, score) }

    /// 상품만 찍힌 사진에서 자리를 스스로 찾아 오린다. 사람이 있거나 조금이라도 뜯겼으면 nil이다.
    static func alone(_ whole: CGImage) -> ProductCut? {
        guard person(whole) == nil, let found = foreground(whole) else { return nil }
        var grid = Grid(width: whole.width, height: whole.height)
        grid.add(found, at: CGRect(x: 0, y: 0, width: whole.width, height: whole.height))
        grid.keepPieces()
        guard let extent = grid.extent else { return nil }
        let w = CGFloat(whole.width), h = CGFloat(whole.height)
        // 화면 끝에 닿았으면 잘린 상품이다.
        guard extent.minX > w * 0.01, extent.minY > h * 0.01, extent.maxX < w * 0.99, extent.maxY < h * 0.99, !hasMore(whole, outside: extent.insetBy(dx: -w * 0.02, dy: -h * 0.02)) else { return nil }
        let box = CGRect(x: extent.minX / w, y: extent.minY / h, width: extent.width / w, height: extent.height / h)
        let best = [0.12, 0.3].compactMap { cut(whole, box: box, margin: $0, person: nil, by: foreground) }.max { $0.score < $1.score }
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
        var grid = Grid(width: Int(area.width), height: Int(area.height))
        grid.add(found, at: CGRect(x: view.minX - area.minX, y: view.minY - area.minY, width: view.width, height: view.height))
        if let person { grid.remove(person, at: CGRect(x: -area.minX, y: -area.minY, width: full.width, height: full.height)) }
        grid.keepPieces()
        grid.fillHoles()
        guard let extent = grid.extent else { return nil }
        // AI가 알려 준 자리와 견준다. 일부만 남았으면 겹치는 넓이가 작다.
        let aim = place.offsetBy(dx: -area.minX, dy: -area.minY), shared = extent.intersection(aim)
        let fit = shared.isNull ? 0 : shared.width * shared.height / max(1, aim.width * aim.height)
        guard let mask = grid.image?.cropping(to: extent), let cut = photo.cropping(to: extent) else { return nil }
        return ProductCut(photo: cut, mask: mask, score: min(1, Double(fit) * 1.06) * grid.smoothness * grid.fullness)
    }

    // MARK: 바닥에 놓기

    /// 따로 떨어진 조각(상자와 알약 판)이 높이가 다르게 찍혔으면, 나란히 같은 바닥에 놓는다. 그대로 탁자에 얹으면 하나가 공중에 뜬다.
    func grounded() -> ProductCut {
        var grid = Grid(width: mask.width, height: mask.height)
        grid.add(mask, at: CGRect(x: 0, y: 0, width: mask.width, height: mask.height))
        let pieces = grid.pieces(atLeast: 0.01).sorted { $0.rect.midX < $1.rect.midX }
        let low = pieces.map(\.rect.maxY).max() ?? 0
        guard (2...5).contains(pieces.count), pieces.contains(where: { low - $0.rect.maxY > max($0.rect.height, CGFloat(mask.height) * 0.3) * 0.12 }) else { return self }
        let gap = CGFloat(mask.width) * 0.05, width = pieces.reduce(0) { $0 + $1.rect.width } + gap * CGFloat(pieces.count - 1), height = pieces.map(\.rect.height).max()!
        func lay(_ image: (Grid.Piece) -> CGImage?) -> CGImage? {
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

    // MARK: 맥의 기능

    /// 맥의 배경 분리 기능으로 만든 가림판. 사진과 크기가 같다.
    /// 한 가지 색 바탕에 놓인 상품. 가장자리에서 바탕색을 따라 들어가며 지우고 남은 곳이다. 바탕이 한 가지 색이 아니면 nil이다.
    /// `limit`은 바탕색과 이만큼(0~255) 다르면 상품으로 본다는 뜻이다.
    private static func apart(_ image: CGImage, limit: Int) -> CGImage? {
        let w = image.width, h = image.height
        guard w > 8, h > 8, let ctx = makeContext(w, h) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let px = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let row = ctx.bytesPerRow
        let rim = (0..<w).flatMap { [$0, (h - 1) * w + $0] } + (0..<h).flatMap { [$0 * w, $0 * w + w - 1] }
        func color(_ i: Int, _ c: Int) -> Int { Int(px[i / w * row + i % w * 4 + c]) }
        let ground = (0..<3).map { c in rim.map { color($0, c) }.sorted()[rim.count / 2] }
        func isGround(_ i: Int, _ limit: Int) -> Bool { (0..<3).allSatisfy { abs(color(i, $0) - ground[$0]) <= limit } }
        guard rim.count(where: { isGround($0, 10) }) * 10 > rim.count * 7 else { return nil }
        var mask = [UInt8](repeating: 255, count: w * h), next = rim.filter { isGround($0, limit) }
        for i in next { mask[i] = 0 }
        while let i = next.popLast() {
            let x = i % w, y = i / w
            for (near, ok) in [(i - 1, x > 0), (i + 1, x < w - 1), (i - w, y > 0), (i + w, y < h - 1)] where ok && mask[near] == 255 && isGround(near, limit) { mask[near] = 0; next.append(near) }
        }
        // 컵 손잡이 안쪽처럼 바깥과 이어지지 않은 바탕도 지운다. 흰 라벨과 헷갈리지 않게, 맥의 기능도 상품이 아니라고 본 곳만 지운다.
        var inside = Grid(width: w, height: h)
        inside.mark { mask[$0] == 255 && isGround($0, limit) }
        let holes = inside.pieces(atLeast: 0).filter { $0.cells.count * 250 > w * h }
        if !holes.isEmpty, let found = foreground(image) {
            var product = Grid(width: w, height: h)
            product.add(found, at: CGRect(x: 0, y: 0, width: w, height: h))
            for hole in holes where hole.cells.count(where: { !product.isSolid($0) }) * 10 > hole.cells.count * 8 { for i in hole.cells { mask[i] = 0 } }
        }
        return Grid.image(mask, w, h)
    }

    private static func foreground(_ image: CGImage) -> CGImage? {
        let request = VNGenerateForegroundInstanceMaskRequest(), handler = VNImageRequestHandler(cgImage: image)
        guard (try? handler.perform([request])) != nil, let found = request.results?.first,
              let buffer = try? found.generateScaledMaskForImage(forInstances: found.allInstances, from: handler) else { return nil }
        return gray(buffer)
    }

    /// 사람인 곳이 흰 그림. 사람이 없으면 nil이다.
    private static func person(_ image: CGImage) -> CGImage? {
        let faces = VNDetectHumanRectanglesRequest(), request = VNGeneratePersonSegmentationRequest()
        faces.upperBodyOnly = true
        request.qualityLevel = .accurate
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        guard (try? VNImageRequestHandler(cgImage: image).perform([faces, request])) != nil, faces.results?.isEmpty == false, let buffer = request.results?.first?.pixelBuffer else { return nil }
        return gray(buffer)
    }

    private static func gray(_ buffer: CVPixelBuffer) -> CGImage? {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer), row = CVPixelBufferGetBytesPerRow(buffer)
        let isFloat = CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_OneComponent32Float
        var px = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h {
            let line = base.advanced(by: y * row)
            if isFloat { let line = line.assumingMemoryBound(to: Float.self); for x in 0..<w { px[y * w + x] = UInt8(min(1, max(0, line[x])) * 255) } }
            else { let line = line.assumingMemoryBound(to: UInt8.self); for x in 0..<w { px[y * w + x] = line[x] } }
        }
        return Grid.image(px, w, h)
    }
}

/// 가림판을 칸마다 살피는 표. 흰 곳(127보다 큰 값)이 상품이다.
private struct Grid {
    struct Piece { let cells: [Int]; let rect: CGRect }
    let w: Int, h: Int
    private var px: [UInt8]

    init(width: Int, height: Int) { (w, h, px) = (width, height, [UInt8](repeating: 0, count: width * height)) }

    static func image(_ px: [UInt8], _ w: Int, _ h: Int) -> CGImage? {
        CGDataProvider(data: Data(px) as CFData).flatMap {
            CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: w, space: CGColorSpace(name: CGColorSpace.linearGray)!, bitmapInfo: [], provider: $0, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        }
    }

    var image: CGImage? { Self.image(px, w, h) }

    func image(of piece: Piece) -> CGImage? {
        var only = [UInt8](repeating: 0, count: w * h)
        // 가장자리의 부드러운 칸도 함께 담는다.
        for i in piece.cells { for dy in -2...2 { for dx in -2...2 { let x = i % w + dx, y = i / w + dy; if x >= 0, x < w, y >= 0, y < h { only[y * w + x] = px[y * w + x] } } } }
        return Self.image(only, w, h)
    }

    /// 다른 그림을 이 표의 크기로 옮긴 값. `place`는 왼쪽 위가 0이다.
    private func values(_ image: CGImage, _ place: CGRect) -> [UInt8] {
        var made = [UInt8](repeating: 0, count: w * h)
        guard let ctx = CGContext(data: &made, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpace(name: CGColorSpace.linearGray)!, bitmapInfo: 0) else { return made }
        ctx.draw(image, in: CGRect(x: place.minX, y: CGFloat(h) - place.maxY, width: place.width, height: place.height))
        return made
    }

    func isSolid(_ i: Int) -> Bool { px[i] > 127 }

    /// 조건에 맞는 칸만 희게 칠한다.
    mutating func mark(_ isOn: (Int) -> Bool) { for i in px.indices { px[i] = isOn(i) ? 255 : 0 } }

    mutating func add(_ image: CGImage, at place: CGRect) { px = values(image, place) }

    mutating func remove(_ image: CGImage, at place: CGRect) {
        let other = values(image, place)
        for i in px.indices where other[i] > 100 { px[i] = 0 }
    }

    /// 이어진 칸끼리 묶은 조각. `share`는 전체 흰 곳에서 차지해야 하는 비율이다.
    func pieces(atLeast share: Double) -> [Piece] {
        var seen = [Bool](repeating: false, count: px.count), found: [Piece] = [], total = 0
        for start in px.indices where px[start] > 127 && !seen[start] {
            var cells = [start], n = 0, (left, right, top, bottom) = (w, 0, h, 0)
            seen[start] = true
            while n < cells.count {
                let i = cells[n], x = i % w, y = i / w
                n += 1
                (left, right, top, bottom) = (min(left, x), max(right, x), min(top, y), max(bottom, y))
                for (next, ok) in [(i - 1, x > 0), (i + 1, x < w - 1), (i - w, y > 0), (i + w, y < h - 1)] where ok && px[next] > 127 && !seen[next] { seen[next] = true; cells.append(next) }
            }
            total += cells.count
            found.append(Piece(cells: cells, rect: CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)))
        }
        return found.filter { Double($0.cells.count) >= Double(total) * share }
    }

    /// 아주 작은 조각(사람의 소매 끝, 배경 부스러기)을 지운다.
    mutating func keepPieces() {
        let kept = pieces(atLeast: 0.02)
        var clean = [UInt8](repeating: 0, count: px.count)
        for piece in kept { for i in piece.cells { for next in [i, i - 1, i + 1, i - w, i + w] where px.indices.contains(next) { clean[next] = px[next] } } }
        px = clean
    }

    /// 바깥과 이어지지 않은 작은 검은 곳을 메운다. 글자나 밝은 무늬가 구멍으로 뚫리곤 한다. 손잡이 구멍처럼 큰 것은 남긴다.
    mutating func fillHoles() {
        var flipped = self
        for i in px.indices { flipped.px[i] = px[i] > 127 ? 0 : 255 }
        let solid = px.count(where: { $0 > 127 })
        for piece in flipped.pieces(atLeast: 0) where piece.rect.minX > 0 && piece.rect.minY > 0 && Int(piece.rect.maxX) < w && Int(piece.rect.maxY) < h && Double(piece.cells.count) < Double(solid) * 0.03 {
            for i in piece.cells { px[i] = 255 }
        }
    }

    /// 흰 곳을 둘러싼 자리.
    var extent: CGRect? { pieces(atLeast: 0).map(\.rect).reduce(nil) { $0?.union($1) ?? $1 } }

    /// 속이 찬 정도. 전체를 고무줄로 두른 넓이와 견준다. 상자 앞면이 통째로 뜯긴 것은 둘레가 매끈해도 여기서 낮게 나온다.
    /// 부스러기만 남았으면 0이다.
    var fullness: Double {
        let all = pieces(atLeast: 0.02), solid = all.reduce(0) { $0 + $1.cells.count }
        guard let extent, Double(solid) > Double(extent.width * extent.height) * 0.25 else { return 0 }
        // 줄마다 왼쪽 끝과 오른쪽 끝만 있으면 고무줄을 두를 수 있다.
        var ends: [Int: (Int, Int)] = [:]
        for piece in all { for i in piece.cells { let x = i % w, y = i / w, old = ends[y] ?? (x, x); ends[y] = (min(old.0, x), max(old.1, x)) } }
        let rows = ends.sorted { $0.key < $1.key }
        func side(_ points: [(Int, Int)]) -> [(Int, Int)] {
            var kept: [(Int, Int)] = []
            for p in points {
                while kept.count > 1, case let (a, b) = (kept[kept.count - 2], kept[kept.count - 1]), (b.0 - a.0) * (p.1 - a.1) - (b.1 - a.1) * (p.0 - a.0) <= 0 { kept.removeLast() }
                kept.append(p)
            }
            return kept
        }
        let ring = side(rows.map { ($0.value.1 + 1, $0.key) }) + side(rows.reversed().map { ($0.value.0, $0.key) })
        let around = ring.indices.reduce(0) { let a = ring[$1], b = ring[($1 + 1) % ring.count]; return $0 + a.0 * b.1 - b.0 * a.1 }
        return 0.5 + 0.5 * min(1, Double(solid) * 2 / Double(max(1, abs(around))))
    }

    /// 둘레가 매끈한 정도. 좁게 팬 곳을 메웠을 때 넓이가 얼마나 늘어나는지로 잰다. 뜯긴 것은 많이 늘어난다.
    var smoothness: Double {
        let side = max(w, h), scale = 160 / Double(side), sw = max(1, Int(Double(w) * scale)), sh = max(1, Int(Double(h) * scale)), r = 9, pw = sw + r * 2, ph = sh + r * 2
        guard let image else { return 0 }
        var small = Grid(width: pw, height: ph)
        small.add(image, at: CGRect(x: r, y: r, width: sw, height: sh))
        let before = small.px.map { $0 > 127 }
        /// 둥근 붓으로 넓히기. 줄이기는 뒤집어서 넓힌다.
        func spread(_ a: [Bool]) -> [Bool] {
            var b = a
            for y in 0..<ph { for x in 0..<pw where a[y * pw + x] && ((x > 0 && !a[y * pw + x - 1]) || (x < pw - 1 && !a[y * pw + x + 1]) || (y > 0 && !a[(y - 1) * pw + x]) || (y < ph - 1 && !a[(y + 1) * pw + x])) {
                for dy in -r...r { for dx in -r...r where dx * dx + dy * dy <= r * r { let nx = x + dx, ny = y + dy; if nx >= 0, nx < pw, ny >= 0, ny < ph { b[ny * pw + nx] = true } } }
            } }
            return b
        }
        // 떨어진 조각 사이가 이어져 보이지 않게 조각마다 따로 잰다.
        var old = 0, new = 0
        for piece in small.pieces(atLeast: 0.02) {
            var one = [Bool](repeating: false, count: before.count)
            for i in piece.cells { one[i] = true }
            let closed = spread(spread(one).map { !$0 }).map { !$0 }
            old += piece.cells.count
            new += closed.count(where: { $0 })
        }
        return new > 0 ? min(1, Double(old) / Double(new)) : 0
    }
}
