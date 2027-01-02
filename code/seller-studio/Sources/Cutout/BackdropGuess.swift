import Foundation

/// 상품 둘레에 보이는 배경에서, 상품에 가린 자리의 배경색을 미루어 안다. 자리를 주면 색을 돌려주는 함수를 만든다.
enum BackdropGuess {
    /// 배경의 한 점. 자리는 왼쪽 위가 0, 오른쪽 아래가 1이다.
    typealias Sample = (x: Double, y: Double, color: [Double])

    /// 사진을 바둑판으로 나눠 칸마다 배경색을 재고, 상품에 덮인 칸은 이웃 칸의 색으로 채워 나간다.
    static func nearby(_ samples: [Sample]) -> ((Double, Double) -> [Double])? {
        let n = 24
        func place(_ x: Double, _ y: Double) -> Int { min(n - 1, Int(y * Double(n))) * n + min(n - 1, Int(x * Double(n))) }
        var sums = [[Double]](repeating: [0, 0, 0, 0], count: n * n)
        for one in samples { let i = place(one.x, one.y); for c in 0..<3 { sums[i][c] += one.color[c] }; sums[i][3] += 1 }
        var backs: [[Double]?] = sums.map { one in one[3] > 2 ? (0..<3).map { one[$0] / one[3] } : nil }
        guard backs.contains(where: { $0 != nil }) else { return nil }
        while backs.contains(where: { $0 == nil }) {
            let old = backs
            for i in old.indices where old[i] == nil {
                let near = [(i - 1, i % n > 0), (i + 1, i % n < n - 1), (i - n, i >= n), (i + n, i < n * (n - 1))].compactMap { $0.1 ? old[$0.0] : nil }
                if !near.isEmpty { backs[i] = (0..<3).map { c in near.reduce(0) { $0 + $1[c] } / Double(near.count) } }
            }
        }
        let full = backs.compactMap(\.self)
        return { full[place($0, $1)] }
    }

    /// 배경 전체의 색 변화를 완만하게 휘는 면 하나로 맞춘다. 동떨어진 점은 빼고 다시 맞춘다.
    static func smooth(_ samples: [Sample]) -> ((Double, Double) -> [Double])? {
        func terms(_ x: Double, _ y: Double) -> [Double] { [1, x, y, x * x, x * y, y * y] }
        var used = samples, fit: [[Double]] = []
        func guess(_ fit: [[Double]], _ x: Double, _ y: Double) -> [Double] { let t = terms(x, y); return fit.map { zip($0, t).reduce(0) { $0 + $1.0 * $1.1 } } }
        for _ in 0..<3 {
            let rows = used.map { terms($0.x, $0.y) }, made = (0..<3).compactMap { c in solve(rows, used.map { $0.color[c] }) }
            guard made.count == 3 else { return nil }
            fit = made
            used = samples.filter { one in zip(guess(made, one.x, one.y), one.color).allSatisfy { abs($0 - $1) < 24 } }
        }
        return { [fit] in guess(fit, $0, $1) }
    }

    /// `rows`의 여섯 값에 곱해 더하면 `values`에 가장 가까워지는 여섯 수.
    private static func solve(_ rows: [[Double]], _ values: [Double]) -> [Double]? {
        let n = 6
        var m = [[Double]](repeating: [Double](repeating: 0, count: n + 1), count: n)
        for (row, value) in zip(rows, values) { for i in 0..<n { for j in 0..<n { m[i][j] += row[i] * row[j] }; m[i][n] += row[i] * value } }
        for i in 0..<n {
            guard let top = (i..<n).max(by: { abs(m[$0][i]) < abs(m[$1][i]) }), abs(m[top][i]) > 1e-9 else { return nil }
            m.swapAt(i, top)
            for j in 0..<n where j != i { let k = m[j][i] / m[i][i]; for c in i...n { m[j][c] -= k * m[i][c] } }
        }
        return (0..<n).map { m[$0][n] / m[$0][$0] }
    }
}
