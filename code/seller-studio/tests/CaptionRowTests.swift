import AppKit

/// 숏폼 자막의 줄이 낱말 묶음 가운데서 바뀌지 않는지.
func captionRowTests() {
    /// 글자마다 폭이 1인 것으로 보고 나눈 줄.
    func captionRows(_ text: String, _ width: CGFloat) -> [String] {
        let words = text.split(separator: " ").map(String.init)
        return ShortsRenderer.rows(words, widths: words.map { CGFloat($0.count) }, space: 1, width: width).map { $0.map { words[$0] }.joined(separator: " ") }
    }
    check("\"한 번\"을 두 줄로 나누지 않는다", captionRows("하루 한 번, 콜라겐 시간", 7) == ["하루 한 번,", "콜라겐 시간"])
    check("좁아도 \"한 번\"은 붙어 있다", captionRows("하루 한 번, 콜라겐 시간", 5) == ["하루", "한 번,", "콜라겐", "시간"])
    check("\"먹을 수\"를 두 줄로 나누지 않는다", captionRows("어디서나 편히 먹을 수 있어요", 9).contains { $0.contains("먹을 수") })
    check("줄 길이를 비슷하게 맞춘다", captionRows("아침 식탁 위에 하나", 9) == ["아침 식탁", "위에 하나"])
}
