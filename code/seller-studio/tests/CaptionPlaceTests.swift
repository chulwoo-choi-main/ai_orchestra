import AppKit

/// 숏폼 자막이 사진에 적힌 글자를 가리지 않는지.
func captionPlaceTests() {
    /// 이 사진으로 만든 첫 장면이 화면을 가득 채우는지.
    func fills(_ image: CGImage, staged: Bool = false) -> Bool {
        let copy = ShortsCopy(productName: "시험", design: .init(concept: "", background: "#FFFFFF", accent: "#336633", pop: "#DD2277", type: "impact", shape: "soft", motion: "bold"),
                              scenes: [], youtubeTitle: "", youtubeDescription: "", instagramCaption: "", hashtags: [], checkItems: [])
        let scene = ShortsCopy.Scene(layout: "full", label: "", caption: "콜라겐도 *한 번에*", narration: "", visual: "")
        return ShortsRenderer.SceneBuilder(scene: scene, productName: "시험", assets: [Asset(image: image, staged: staged)], index: 0, isLast: false, look: .init(copy), start: 0, duration: 3).build().frame.height == ShortsRenderer.H
    }
    check("글자가 없는 사진은 화면을 채운다", fills(photo(words: nil)))
    check("새로 그린 이미지는 그대로 화면을 채운다", fills(photo(words: "글루타치온도 챙기고 싶어요"), staged: true))
    check("자막 자리에 글자가 있는 사진은 자막과 따로 놓는다", !fills(photo(words: "글루타치온도 챙기고 싶어요")))
}
