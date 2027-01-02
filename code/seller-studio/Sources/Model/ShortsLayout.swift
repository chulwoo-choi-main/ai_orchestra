import CoreGraphics

/// 숏폼 장면의 구성 이름. 문구를 쓰는 곳과 영상을 그리는 곳이 함께 쓴다.
enum ShortsLayout {
    /// 이미지가 들어가는 구성과 알맞은 가로세로 비율.
    static let images: [String: CGFloat] = ["full": 0.5625, "bottom": 0.5625, "sticker": 0.5625, "split": 1, "card": 0.8, "circle": 1]
    static let all = ["full", "bottom", "sticker", "split", "card", "circle", "type", "band"]
}
