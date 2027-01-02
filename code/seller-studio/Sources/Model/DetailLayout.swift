import CoreGraphics

/// 상세페이지 구역의 구성 이름. 문구를 쓰는 곳과 페이지를 그리는 곳이 함께 쓴다.
enum DetailLayout {
    /// 이미지가 들어가는 구성과, 만들 이미지의 가로÷세로 비율.
    static let images: [String: CGFloat] = ["poster": 0.8, "caption": 0.8, "split": 0.62, "overlap": 1, "frame": 1.25, "circle": 1, "slant": 0.95, "scenes": 0.85, "point": 1, "gallery": 1, "worn": 0.85, "detail": 1, "process": 1, "size": 1, "tiles": 1.25]
    /// 사진마다 설명이 하나씩 붙는 구성.
    static let photoLists = ["scenes", "gallery", "worn", "detail", "process"]
    static let heroes = ["poster", "caption", "split", "overlap", "circle", "slant", "frame"]
    /// 크게 강조하거나 사실을 모아 보여 주는 구성. 양식이 있는 페이지에서만 쓴다.
    static let strong = ["spotlight", "meter", "reasons", "around"]
    static let items = ["cards", "steps", "bubbles", "stickers", "checks", "compare", "number", "table"]
    static let all = ["poster", "caption", "split", "overlap", "frame", "circle", "slant", "scenes", "point", "gallery", "worn", "detail", "process", "size", "tiles", "statement"] + items + strong

    /// "1,000%"의 1000. 비율이 아니면 nil.
    static func percent(_ text: String) -> Double? {
        text.firstMatch(of: #/([0-9][0-9,]*(?:\.[0-9]+)?)\s*%/#).flatMap { Double($0.output.1.replacingOccurrences(of: ",", with: "")) }
    }
}
