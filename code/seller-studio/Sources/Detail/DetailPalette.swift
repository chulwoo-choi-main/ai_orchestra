import Foundation

/// 상세페이지 한 장에서 쓰는 색. 글자가 읽히도록 강조색을 고른다.
struct DetailPalette {
    /// 넓은 바탕, 옅은 보조 바탕, 짙은 바탕.
    let page: RGB, surface: RGB, deep: RGB
    /// 강조색과, 그 옆에서 돋보이는 색.
    let accent: RGB, pop: RGB
    /// 어두운 바탕의 양식인지.
    let isDark: Bool
    /// 색이 도는 옅은 바탕. 구역 몇 개에만 쓴다.
    var tint: RGB { if isDark { return surface }; var c = pop.mixed(.white, 0.8); while c.luminance < 0.74 { c = c.mixed(.white, 0.2) }; return c }

    init(_ d: DetailCopy.Design) {
        let black = RGB(r: 0, g: 0, b: 0)
        var accent = RGB(hex: d.accent) ?? RGB.ink, pop = RGB(hex: d.pop) ?? accent.mixed(.white, 0.7)
        // 어두운 양식은 강조색이 도는 아주 짙은 바탕을 쓴다.
        isDark = d.format == "night"
        var dark = accent
        if isDark { while dark.luminance > 0.011 { dark = dark.mixed(black, 0.2) } }
        // 타일 양식은 판 사이로 보이는 바탕에도 색이 돈다.
        let page = isDark ? dark : RGB(hex: d.background) ?? .white
        self.page = page
        // 아이보리나 하늘색처럼 옅은 강조색은 흰 바탕에 묻힌다. 더 진한 색과 자리를 바꾸거나 진하게 만든다.
        if accent.contrast(page) < 2.4, pop.contrast(page) > accent.contrast(page) { swap(&accent, &pop) }
        for _ in 0..<8 where accent.contrast(page) < 2.4 { accent = accent.mixed(isDark ? .white : black, 0.12) }
        surface = isDark ? page.mixed(.white, 0.07) : RGB(hex: d.surface) ?? accent.mixed(.white, 0.9)
        deep = isDark ? page.mixed(.white, 0.07) : accent.mixed(black, 0.68)
        (self.accent, self.pop) = (accent, pop)
    }

    /// 바탕색에 맞춰 글자색과 강조색을 읽히는 색으로 정한다.
    func tone(_ bg: RGB) -> String {
        let text = bg.textColor
        let same = bg.contrast(accent) < 1.6
        // 어두운 바탕에서는 둘 중 더 환한 색으로 강조한다. 어두운 색을 억지로 밝히면 회색처럼 흐려진다.
        let bright = accent.luminance > pop.luminance ? accent : pop
        let mark = (bg.luminance < 0.12 ? bright : same ? pop : accent).readable(on: bg)
        return "background:\(bg.hex);--bg:\(bg.hex);color:\(text.hex);--hl:\(mark.hex);--hlt:\(mark.textColor.hex);--mute:\(text.mixed(bg, 0.22).hex);--mk:\(mark.mixed(bg, 0.72).hex);--line:\(text.mixed(bg, 0.82).hex);--text:\(text.hex)"
    }
}
