import Foundation

/// 상세페이지 한 장에서 쓰는 색. 글자가 읽히도록 강조색을 고른다.
struct DetailPalette {
    /// 넓은 바탕, 옅은 보조 바탕, 짙은 바탕.
    let page: RGB, surface: RGB, deep: RGB
    /// 강조색과, 그 옆에서 돋보이는 색.
    let accent: RGB, pop: RGB
    /// 색이 도는 옅은 바탕. 구역 몇 개에만 쓴다.
    var tint: RGB { var c = pop.mixed(.white, 0.8); while c.luminance < 0.74 { c = c.mixed(.white, 0.2) }; return c }

    init(_ d: DetailCopy.Design) {
        page = RGB(hex: d.background) ?? .white
        var accent = RGB(hex: d.accent) ?? RGB.ink, pop = RGB(hex: d.pop) ?? accent.mixed(.white, 0.7)
        // 아이보리나 하늘색처럼 옅은 강조색은 흰 바탕에 묻힌다. 더 진한 색과 자리를 바꾸거나 진하게 만든다.
        if accent.contrast(page) < 2.4, pop.contrast(page) > accent.contrast(page) { swap(&accent, &pop) }
        for _ in 0..<8 where accent.contrast(page) < 2.4 { accent = accent.mixed(RGB(r: 0, g: 0, b: 0), 0.12) }
        surface = RGB(hex: d.surface) ?? accent.mixed(.white, 0.9)
        deep = accent.mixed(RGB(r: 0, g: 0, b: 0), 0.68)
        (self.accent, self.pop) = (accent, pop)
    }

    /// 바탕색에 맞춰 글자색과 강조색을 읽히는 색으로 정한다.
    func tone(_ bg: RGB) -> String {
        let text = bg.textColor
        let same = bg.contrast(accent) < 1.6
        // 어두운 바탕에서는 둘 중 더 환한 색으로 강조한다. 어두운 색을 억지로 밝히면 회색처럼 흐려진다.
        let bright = accent.luminance > pop.luminance ? accent : pop
        let mark = (bg.luminance < 0.12 ? bright : same ? pop : accent).readable(on: bg)
        return "background:\(bg.hex);color:\(text.hex);--hl:\(mark.hex);--hlt:\(mark.textColor.hex);--mute:\(text.mixed(bg, 0.22).hex);--mk:\(mark.mixed(bg, 0.72).hex);--line:\(text.mixed(bg, 0.82).hex);--text:\(text.hex)"
    }
}
