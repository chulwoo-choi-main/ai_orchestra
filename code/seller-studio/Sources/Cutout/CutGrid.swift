import CoreGraphics
import Foundation

/// 가림판을 칸마다 살피는 표. 흰 곳(127보다 큰 값)이 상품이다.
struct CutGrid {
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

    /// 흰 칸의 수.
    var count: Int { px.count(where: { $0 > 127 }) }

    /// 조건에 맞는 칸만 희게 칠한다.
    mutating func mark(_ isOn: (Int) -> Bool) { for i in px.indices { px[i] = isOn(i) ? 255 : 0 } }

    mutating func add(_ image: CGImage, at place: CGRect) { px = values(image, place) }

    mutating func erase(_ cells: Set<Int>) { for i in cells { px[i] = 0 } }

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
        var small = CutGrid(width: pw, height: ph)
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
