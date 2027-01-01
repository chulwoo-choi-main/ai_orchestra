import CoreGraphics
import Foundation

/// 모델이 장면의 빛으로 다시 그린 상품에서, 자리가 얼마나 밀렸는지와 빛을 읽어 낸 것.
/// 모델이 그린 상품은 빛과 그림자가 자연스럽지만 글자가 틀린다. 그래서 글자는 사진에서, 빛은 그린 그림에서 가져온다.
struct ProductLight {
    /// 그린 그림의 점마다, 사진 속 상품이 밀린 거리(px)와 빨강·초록·파랑 밝기의 배수.
    private(set) var moveX: [Float], moveY: [Float], gain: [[Float]]
    let width: Int, height: Int
    /// 그린 상품이 사진 속 상품과 얼마나 같은 모양인지(0~1). 낮으면 모양이 바뀐 것이라 쓸 수 없다.
    let score: Double

    /// `flat`은 모델에 보낸 그림(회색 바탕의 상품), `cover`는 상품 자리가 흰 그림, `drawn`은 모델이 그린 그림. 크기가 모두 같다.
    init?(flat: CGImage, cover: CGImage, drawn: CGImage) {
        guard let a = Plane.colors(flat), let b = Plane.colors(drawn), let c = Plane.colors(cover), flat.width == drawn.width, flat.height == drawn.height, cover.width == flat.width, cover.height == flat.height else { return nil }
        let w = flat.width, h = flat.height
        let inside = Plane(w, h, c[1].v.map { $0 > 200 ? 1 : 0 })
        guard let box = inside.extent, box.width > 40, box.height > 40 else { return nil }
        // 큰 명암은 빛에 따라 달라지므로 빼고, 글자와 모서리의 무늬만 견준다.
        let fine = max(4, Int(max(box.width, box.height) * 0.03))
        guard let match = Self.align(Plane.light(a).pattern(fine), Plane.light(b).pattern(fine), inside, box) else { return nil }
        (width, height, score) = (w, h, match.score)
        (moveX, moveY) = (match.x, match.y)

        // 사진 속 상품을 밀린 자리로 옮긴 뒤, 같은 곳끼리 밝기를 견준다. 글자가 조금 틀려도 빛만 남게 둘레와 섞어서 잰다.
        // 가장자리에서는 배경 색이 섞여 밝은 띠가 생기므로, 조금 안쪽의 빛을 바깥까지 이어 쓴다.
        let long = Double(max(box.width, box.height)), edge = max(2, Int(long * 0.008)), soft = max(3, Int(long * 0.012))
        let spot = inside.moved(match.x, match.y).blurred(edge).above(0.97)
        let near = spot.blurred(soft), far = spot.blurred(soft * 4)
        gain = (0..<3).map { k in
            let before = a[k].moved(match.x, match.y).times(spot), after = b[k].times(spot)
            func ratio(_ r: Int, _ weight: Plane) -> [Float] {
                let (x, y) = (before.blurred(r), after.blurred(r))
                // 아주 어두운 색은 조금만 달라도 배수가 커지므로 둘 다에 조금씩 더해 견준다.
                return weight.v.indices.map { weight.v[$0] > 0.002 ? min(1.5, max(0.12, (y.v[$0] + 10 * weight.v[$0]) / (x.v[$0] + 10 * weight.v[$0]))) : 1 }
            }
            let fine = ratio(soft, near), wide = ratio(soft * 4, far)
            return fine.indices.map { let much = min(1, near.v[$0] * 4); return fine[$0] * much + wide[$0] * (1 - much) }
        }
        // 한 색만 크게 바뀌면 빛이 아니라 자리가 조금 어긋난 것이다. 그런 곳에 보랏빛 띠가 생기지 않게 막는다.
        for i in 0..<w * h {
            let all = gain[0][i] * 0.3 + gain[1][i] * 0.59 + gain[2][i] * 0.11
            for k in 0..<3 { gain[k][i] = min(all * 1.12, max(all * 0.35, gain[k][i])) }
        }
    }

    /// 글자가 어긋나 보이지 않는 가장 낮은 점수.
    static let enough = 0.5

    /// 사진 속 상품(`item`)을 그린 자리로 옮기고 장면의 빛을 입혀 `back` 위에 놓는다. `edge`는 상품 자리가 흰 그림이다. 셋의 크기가 같다.
    func dressed(_ item: CGImage, _ edge: CGImage, over back: CGImage) -> CGImage? {
        let w = back.width, h = back.height
        guard let a = Plane.colors(item), let m = Plane.colors(edge)?[1], item.width == w, item.height == h, edge.width == w, edge.height == h, let ctx = makeContext(w, h) else { return nil }
        ctx.draw(back, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let px = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let k = Float(w) / Float(width), row = ctx.bytesPerRow
        let mx = Plane(width, height, moveX), my = Plane(width, height, moveY), g = gain.map { Plane(width, height, $0) }
        // 가장자리에 남은 옛 배경 색을 조금 깎고, 그린 상품의 가장자리와 부드럽게 잇는다.
        let soft = m.blurred(max(2, Int((k * 1.6).rounded())))
        for y in 0..<h { for x in 0..<w {
            let sx = (Float(x) + 0.5) / k - 0.5, sy = (Float(y) + 0.5) / k - 0.5
            let fx = Float(x) + mx.at(sx, sy) * k, fy = Float(y) + my.at(sx, sy) * k
            guard fx >= 0, fy >= 0, fx < Float(w), fy < Float(h) else { continue }
            let much = min(1, max(0, (soft.at(fx, fy) / 255 - 0.72) * 4))
            guard much > 0 else { continue }
            for c in 0..<3 {
                let i = y * row + x * 4 + 2 - c, lit = min(255, a[c].at(fx, fy) * g[c].at(sx, sy))
                px[i] = UInt8(Float(px[i]) * (1 - much) + lit * much)
            }
        } }
        return ctx.makeImage()
    }

    // MARK: 자리 맞추기

    /// 상품을 작은 조각으로 나눠 조각마다 어디로 밀렸는지 찾고, 매끈하게 이어 점마다의 거리로 만든다.
    private static func align(_ old: Plane, _ new: Plane, _ inside: Plane, _ box: CGRect) -> (x: [Float], y: [Float], score: Double)? {
        // 먼저 작게 줄여 전체가 밀리고 커진 정도를 찾는다. 모델은 상품을 거의 제자리에 그린다. 멀리까지 찾으면 옆 상자의 똑같은 글자에 잘못 맞추므로 가까운 곳만 본다.
        let k = 4, so = old.shrunk(k), sn = new.shrunk(k), si = inside.shrunk(k), small = box.applying(.init(scaleX: 1 / CGFloat(k), y: 1 / CGFloat(k)))
        let cx = Float(box.midX) / Float(k), cy = Float(box.midY) / Float(k), reach = max(4, Int(max(box.width, box.height) * 0.05) / k)
        var best = (ncc: -1.0, dx: 0, dy: 0, sx: Float(1), sy: Float(1))
        func search(_ xs: ClosedRange<Int>, _ ys: ClosedRange<Int>, _ wide: [Float], _ tall: [Float]) {
            for sx in wide { for sy in tall where abs(sx - sy) < 0.13 { for dy in ys { for dx in xs {
                let ncc = so.likeness(sn, rect: small, mask: si) { x, y in (cx + (x - cx) * sx + Float(dx), cy + (y - cy) * sy + Float(dy)) }
                if ncc > best.ncc { best = (ncc, dx, dy, sx, sy) }
            } } } }
        }
        // 옆면에 빛이 들면 명암이 뒤집혀 전체로는 덜 닮아 보인다. 옮겨서 뚜렷이 나아질 때만 옮긴다.
        search(0...0, 0...0, [1], [1])
        let still = best
        search(-reach...reach, -reach...reach, [0.94, 1, 1.06], [0.94, 1, 1.06])
        let (x, y, around) = (best.dx, best.dy, stride(from: Float(-0.04), through: 0.04, by: 0.02))
        let (wide, tall) = (around.map { [s = best.sx] in s + $0 }, around.map { [s = best.sy] in s + $0 })
        search(x - 3...x + 3, y - 3...y + 3, wide, tall)
        if best.ncc < max(0.35, still.ncc + 0.08) { best = still }
        let fx = Float(box.midX), fy = Float(box.midY)
        /// 전체로 본 자리.
        func rough(_ x: Float, _ y: Float) -> (Float, Float) { (fx + (x - fx) * best.sx + Float(best.dx * k), fy + (y - fy) * best.sy + Float(best.dy * k)) }

        // 조각마다 둘레 몇 px 안에서 가장 닮은 자리를 찾는다.
        let long = Float(max(box.width, box.height)), side = max(18, Int(long * 0.09)), step = max(8, side / 2), far = max(5, Int(long * 0.022))
        struct Piece { let x: Float, y: Float, dx: Float, dy: Float, sureX: Float, sureY: Float, ncc: Double }
        var pieces: [Piece] = []
        for y in stride(from: Int(box.minY) + side / 2, through: Int(box.maxY) - side / 2, by: step) { for x in stride(from: Int(box.minX) + side / 2, through: Int(box.maxX) - side / 2, by: step) where inside[x, y] > 0.5 {
            let rect = CGRect(x: x - side / 2, y: y - side / 2, width: side, height: side), n = far * 2 + 1
            var found = [Double](repeating: -1, count: n * n), top = 0
            for j in 0..<n { for i in 0..<n {
                found[j * n + i] = old.likeness(new, rect: rect, mask: inside) { px, py in let p = rough(px, py); return (p.0 + Float(i - far), p.1 + Float(j - far)) }
                // 똑같은 글자가 여럿이면 가까운 것을 고른다.
                found[j * n + i] -= 0.012 * Double((i - far) * (i - far) + (j - far) * (j - far)).squareRoot()
                if found[j * n + i] > found[top] { top = j * n + i }
            } }
            let ncc = found[top], i = top % n, j = top / n, near = 2
            // 가로줄만 있는 조각은 옆으로 밀려도 똑같아 보인다. 방향마다 따로 믿을 만한지 잰다.
            func sure(_ a: Int, _ b: Int) -> Float { Float(max(0, ncc - max(a < 0 ? ncc : found[a], b < 0 ? ncc : found[b]))) }
            let sx = sure(i >= near ? top - near : -1, i + near < n ? top + near : -1), sy = sure(j >= near ? top - near * n : -1, j + near < n ? top + near * n : -1)
            guard ncc > 0.4 else { continue }
            pieces.append(Piece(x: Float(x), y: Float(y), dx: Float(i - far), dy: Float(j - far), sureX: sx * Float(ncc), sureY: sy * Float(ncc), ncc: ncc))
        } }
        guard pieces.count >= 4 else { return nil }

        // 믿을 만한 조각일수록, 가까울수록 많이 따른다. 어긋난 조각 하나에 글자가 휘지 않게 넓게 섞는다.
        let grid = 16, gw = old.w / grid + 2, gh = old.h / grid + 2, spread = long * 0.13
        func field(_ value: (Piece) -> (Float, Float)) -> [Float] {
            let middle = pieces.map(value), total = middle.reduce(0) { $0 + $1.1 }
            let mean = total > 0 ? middle.reduce(0) { $0 + $1.0 * $1.1 } / total : 0
            return (0..<gw * gh).map { g in
                let x = Float(g % gw * grid), y = Float(g / gw * grid)
                var sum = mean * 0.02, all: Float = 0.02
                for (piece, one) in zip(pieces, middle) {
                    let d = ((piece.x - x) * (piece.x - x) + (piece.y - y) * (piece.y - y)) / (2 * spread * spread)
                    let much = one.1 * exp(-d)
                    sum += one.0 * much; all += much
                }
                return sum / all
            }
        }
        let fieldX = field { ($0.dx, $0.sureX) }, fieldY = field { ($0.dy, $0.sureY) }
        func read(_ f: [Float], _ x: Int, _ y: Int) -> Float {
            let gx = x / grid, gy = y / grid, u = Float(x % grid) / Float(grid), v = Float(y % grid) / Float(grid), i = gy * gw + gx
            return (f[i] * (1 - u) + f[i + 1] * u) * (1 - v) + (f[i + gw] * (1 - u) + f[i + gw + 1] * u) * v
        }
        // 그린 그림의 점에서 거꾸로 사진의 어느 점인지로 바꾼다. 밀린 거리가 완만해서 한 번 되짚으면 충분하다.
        var mx = [Float](repeating: 0, count: old.w * old.h), my = mx
        for y in 0..<old.h { for x in 0..<old.w {
            var px = (Float(x) - Float(best.dx * k) - fx) / best.sx + fx, py = (Float(y) - Float(best.dy * k) - fy) / best.sy + fy
            let ix = min(old.w - 1, max(0, Int(px))), iy = min(old.h - 1, max(0, Int(py)))
            px -= read(fieldX, ix, iy) / best.sx; py -= read(fieldY, ix, iy) / best.sy
            mx[y * old.w + x] = px - Float(x); my[y * old.w + x] = py - Float(y)
        } }
        // 다 옮긴 뒤 다시 견줘, 글자와 무늬가 있는 조각 가운데 제자리에 있는 것이 얼마나 되는지 본다.
        let moved = old.moved(mx, my), spot = inside.moved(mx, my)
        var all = 0.0, good = 0.0
        for y in stride(from: Int(box.minY) + side / 2, through: Int(box.maxY) - side / 2, by: step) { for x in stride(from: Int(box.minX) + side / 2, through: Int(box.maxX) - side / 2, by: step) where spot[x, y] > 0.5 {
            let ncc = moved.likeness(new, rect: CGRect(x: x - side / 2, y: y - side / 2, width: side, height: side), mask: spot) { ($0, $1) }
            guard ncc > -1 else { continue }
            all += 1
            good += min(1, max(0, (ncc - 0.2) / 0.4))
        } }
        return (mx, my, all > 0 ? good / all : 0)
    }
}

/// 점마다 숫자 하나가 있는 그림. 맨 위 왼쪽부터 센다.
struct Plane {
    let w: Int, h: Int
    var v: [Float]
    init(_ w: Int, _ h: Int, _ v: [Float]) { (self.w, self.h, self.v) = (w, h, v) }
    subscript(x: Int, y: Int) -> Float { v[y * w + x] }

    /// 빨강, 초록, 파랑(0~255).
    static func colors(_ image: CGImage) -> [Plane]? {
        guard let ctx = makeContext(image.width, image.height) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard let px = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let w = image.width, h = image.height, row = ctx.bytesPerRow
        return [2, 1, 0].map { c in
            var v = [Float](repeating: 0, count: w * h)
            for y in 0..<h { for x in 0..<w { v[y * w + x] = Float(px[y * row + x * 4 + c]) } }
            return Plane(w, h, v)
        }
    }

    static func light(_ c: [Plane]) -> Plane { Plane(c[0].w, c[0].h, c[0].v.indices.map { c[0].v[$0] * 0.3 + c[1].v[$0] * 0.59 + c[2].v[$0] * 0.11 }) }

    var extent: CGRect? {
        var (x0, y0, x1, y1) = (w, h, -1, -1)
        for y in 0..<h { for x in 0..<w where v[y * w + x] > 0.5 { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) } }
        return x1 < 0 ? nil : CGRect(x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1)
    }

    /// 이 값보다 크면 1, 아니면 0.
    func above(_ least: Float) -> Plane { Plane(w, h, v.map { $0 > least ? 1 : 0 }) }

    func times(_ other: Plane) -> Plane { Plane(w, h, zip(v, other.v).map { $0 * $1 }) }

    func shrunk(_ k: Int) -> Plane {
        let sw = w / k, sh = h / k
        return Plane(sw, sh, (0..<sw * sh).map { i in
            var sum: Float = 0
            for y in 0..<k { for x in 0..<k { sum += v[(i / sw * k + y) * w + i % sw * k + x] } }
            return sum / Float(k * k)
        })
    }

    func at(_ x: Float, _ y: Float) -> Float {
        let cx = min(Float(w - 1) - 0.001, max(0, x)), cy = min(Float(h - 1) - 0.001, max(0, y)), ix = Int(cx), iy = Int(cy), u = cx - Float(ix), t = cy - Float(iy), i = iy * w + ix
        return (v[i] * (1 - u) + v[i + 1] * u) * (1 - t) + (v[i + w] * (1 - u) + v[i + w + 1] * u) * t
    }

    /// 점마다 정한 거리만큼 떨어진 곳의 값을 가져온다.
    func moved(_ dx: [Float], _ dy: [Float]) -> Plane {
        Plane(w, h, (0..<w * h).map { at(Float($0 % w) + dx[$0], Float($0 / w) + dy[$0]) })
    }

    /// 둥글게 번지게 한다. 네모로 두 번 섞는다.
    func blurred(_ r: Int) -> Plane {
        var now = v
        for _ in 0..<2 {
            var next = [Float](repeating: 0, count: w * h)
            for y in 0..<h {
                var sum: Float = 0
                for x in -r...r { sum += now[y * w + min(w - 1, max(0, x))] }
                for x in 0..<w { next[y * w + x] = sum / Float(2 * r + 1); sum += now[y * w + min(w - 1, x + r + 1)] - now[y * w + max(0, x - r)] }
            }
            for x in 0..<w {
                var sum: Float = 0
                for y in -r...r { sum += next[min(h - 1, max(0, y)) * w + x] }
                for y in 0..<h { now[y * w + x] = sum / Float(2 * r + 1); sum += next[min(h - 1, y + r + 1) * w + x] - next[max(0, y - r) * w + x] }
            }
        }
        return Plane(w, h, now)
    }

    /// 둘레보다 얼마나 밝거나 어두운지만 남긴 무늬. 밝은 곳과 그늘진 곳의 무늬 세기가 비슷해진다.
    func pattern(_ r: Int) -> Plane {
        let mean = blurred(r), off = Plane(w, h, zip(v, mean.v).map { $0 - $1 }), power = off.times(off).blurred(r)
        return Plane(w, h, zip(off.v, power.v).map { 40 * $0 / ($1 + 9).squareRoot() })
    }

    /// `rect` 안의 무늬가 `other`의 옮긴 자리와 얼마나 닮았는지(-1~1). 밝기가 달라도 무늬가 같으면 높다.
    func likeness(_ other: Plane, rect: CGRect, mask: Plane, _ place: (Float, Float) -> (Float, Float)) -> Double {
        let x0 = max(0, Int(rect.minX)), x1 = min(w - 1, Int(rect.maxX)), y0 = max(0, Int(rect.minY)), y1 = min(h - 1, Int(rect.maxY)), skip = max(1, Int(rect.width) / 24)
        var (n, a, b, aa, bb, ab) = (0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
        for y in stride(from: y0, through: y1, by: skip) { for x in stride(from: x0, through: x1, by: skip) where mask.v[y * w + x] > 0.5 {
            let p = place(Float(x), Float(y)), px = Int(p.0.rounded()), py = Int(p.1.rounded())
            guard px >= 0, py >= 0, px < other.w, py < other.h else { continue }
            let one = Double(v[y * w + x]), two = Double(other.v[py * other.w + px])
            n += 1; a += one; b += two; aa += one * one; bb += two * two; ab += one * two
        } }
        let va = aa * n - a * a, vb = bb * n - b * b
        return n > 20 && va > n * n * 4 && vb > n * n ? (ab * n - a * b) / (va * vb).squareRoot() : -1
    }
}
