import CoreGraphics
import Foundation

/// 상세페이지의 글자 한 덩어리에서 고친 것. 고치지 않은 속성은 nil이다.
struct TextEdit: Codable, Hashable, Sendable {
    /// `*별표*`로 감싼 말은 강조한 말이다. 비우면 그 글자가 빠진다.
    var text: String?
    /// 글자 크기(픽셀).
    var size: Double?
    /// "#rrggbb" 형식. `accent`는 강조한 말의 색이다.
    var color: String?, accent: String?
    /// 글꼴 이름과 100~900의 굵기.
    var font: String?, weight: Int?
    var italic: Bool?
    /// 새로 넣은 글자면 놓을 자리. 원래 있던 글자는 nil이다.
    var spot: TextSpot?

    var isEmpty: Bool { self == TextEdit() }
}

/// 새로 넣은 글자의 왼쪽 위 자리와 처음 모양. 자리는 아무것도 고치지 않은 구역에서 잰 픽셀이라, 위의 글자가 길어지면 함께 밀린다.
struct TextSpot: Codable, Hashable, Sendable {
    let x: Double
    var y: Double
    let size: Double, color: String, accent: String
}

/// 원래 페이지에 있는 글자 한 덩어리와 그 모양.
struct PageText: Codable, Hashable, Sendable {
    /// 구역 번호 × 1000 + 구역 안에서의 순서.
    let id: Int
    let text: String, size: Double, color: String, accent: String?, weight: Int, italic: Bool
    /// 페이지가 정한 폰트. 앞의 것이 이 Mac에 없으면 다음 것으로 보인다(CSS의 font-family).
    let fonts: String
    static func section(_ id: Int) -> Int { id / 1000 }
    /// 구역마다 원래 글자는 이 순서 앞까지, 새로 넣은 글자는 여기서부터 센다.
    static let added = 900
    static func isAdded(_ id: Int) -> Bool { id % 1000 >= added }

    /// 새로 넣은 글자의 처음 모양.
    init(id: Int, spot: TextSpot, fonts: String) { self.init(id: id, text: "", size: spot.size, color: spot.color, accent: spot.accent, weight: 400, italic: false, fonts: fonts) }
    init(id: Int, text: String, size: Double, color: String, accent: String?, weight: Int, italic: Bool, fonts: String) {
        (self.id, self.text, self.size, self.color, self.accent, self.weight, self.italic, self.fonts) = (id, text, size, color, accent, weight, italic, fonts)
    }
}

/// 구역 하나에서 글자가 놓인 자리. 구역의 왼쪽 위에서부터 잰 픽셀이다.
struct TextLayout: Codable, Hashable, Sendable {
    struct Box: Codable, Hashable, Sendable {
        let id: Int, x: Double, y: Double, w: Double, h: Double
        var rect: CGRect { CGRect(x: x, y: y, width: w, height: h) }
    }
    let height: Int
    let boxes: [Box]
    /// 구역 안의 모든 요소의 위아래 끝. 안 보이는 요소는 -1이다. 글자를 고쳐도 순서와 개수가 같아서, 앞뒤를 견주면 어디가 얼마나 밀렸는지 안다.
    let marks: [Double]

    /// 이 배치에서 `row`에 있던 자리가 `new`에서는 어디인지.
    func moved(_ row: Int, to new: TextLayout) -> Int {
        guard row > 0 else { return 0 }
        guard row < height, marks.count == new.marks.count else { return row >= height ? new.height : min(row, new.height) }
        let pairs = zip(marks, new.marks).filter { $0 >= 0 && $1 >= 0 }.sorted { ($0.0, $0.1) < ($1.0, $1.1) }
        var below = (0.0, 0.0), above = (Double(height), Double(new.height))
        for pair in pairs {
            if pair.0 <= Double(row) { below = (pair.0, max(below.1, pair.1)) } else { above = (pair.0, max(below.1, pair.1)); break }
        }
        let part = above.0 > below.0 ? (Double(row) - below.0) / (above.0 - below.0) : 0
        return min(new.height, max(0, Int((below.1 + part * (above.1 - below.1)).rounded())))
    }
}
