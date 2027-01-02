import CoreGraphics
import Foundation

/// 참고영상에서 읽은 구성. 화면을 그대로 옮기지 않고, 장면 순서와 길이, 구도, 글자 자리, 움직임만 따른다.
struct ReferenceOutline: Sendable {
    struct Scene: Sendable { var role: String; var layout: String; var visual: String; var action: String; var guide: ShortsCopy.Guide }
    var mood: String
    var scenes: [Scene]
    var merged = false

    /// 판매자에게 보여 주는 구성.
    var notes: [String] {
        ["참고영상의 분위기: \(mood)"] + scenes.enumerated().map { "장면 \($0.offset + 1) (\(String(format: "%.1f", $0.element.guide.seconds))초) \($0.element.role)" + ($0.element.action == "use" ? ", 쓰는 모습" : $0.element.action == "eat" ? ", 먹는 모습" : "") }
    }

    /// 문구를 쓸 AI에게 알려 줄 장면표.
    var table: String {
        scenes.enumerated().map { i, s in
            let words = s.guide.seconds < 1.3 ? 8 : s.guide.seconds < 2.2 ? 12 : 18
            return "\(i + 1). \(String(format: "%.1f", s.guide.seconds))초 | \(s.role) | action \(s.action) | layout \(s.layout) | 자막 \(words)자 이내 | 음성 \(s.guide.voice == 0 ? "빈 문자열(앞 문장이 이어짐)" : "\(s.guide.voice)자 이내") | 거리 \(s.guide.distance)\(s.guide.part == nil ? "" : "(부분)") | 화면: \(s.visual.isEmpty ? "글자만" : s.visual)"
        }.joined(separator: "\n")
    }
}
