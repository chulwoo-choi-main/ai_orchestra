import AppKit

/// 상세페이지의 큰 글자가 폭을 넘지 않는지.
func bigTextTests() {
    /// CSS(.spotlight .big)와 같은 굵기와 글자 간격으로 잰 폭. 숫자가 있으면 나머지 글자는 0.46배다.
    func drawnWidth(_ text: String, _ size: CGFloat) -> CGFloat {
        let hasNumber = text.contains { $0.isNumber }
        return text.reduce(0) { sum, letter in
            let small = hasNumber && !letter.isNumber && !",.~".contains(letter), own = small ? size * 0.46 : size
            let font = NSFont(name: "Pretendard-Black", size: own) ?? .systemFont(ofSize: own, weight: .black)
            return sum + (String(letter) as NSString).size(withAttributes: [.font: font]).width - own * (small ? 0.03 : 0.05)
        }
    }
    for width in [860, 780] {
        for text in ["인삼명장", "국산", "저온추출공법", "풍기 인삼 명장", "HACCP", "WMWMWM", "1,800mg", "100%", "1986년부터", "36시간", "0kcal"] {
            let size = DetailSections.bigSize(text, width: width)
            // 84px보다 작으면 여러 줄로 쓰므로 넘치지 않는다.
            check("큰 글자 \(text) (\(width)px 페이지, \(size)px)", size < 84 || drawnWidth(text, CGFloat(size)) <= CGFloat(width - 120))
        }
    }
}
