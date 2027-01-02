import CoreGraphics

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
