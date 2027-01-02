import AppKit

/// 장면을 그리는 데 쓰는 자료형.
extension ShortsRenderer {
    /// 영상 전체에 쓰는 모양.
    struct Look {
        let page: RGB, accent: RGB, pop: RGB
        let type: String, shape: String, motion: String
        let seed: Int

        init(_ copy: ShortsCopy) {
            let d = copy.design
            page = RGB(hex: d.background) ?? .white
            let main = RGB(hex: d.accent) ?? .ink
            accent = main.deepened
            pop = (RGB(hex: d.pop) ?? main.mixed(.white, 0.7)).deepened
            (type, shape, motion) = (d.type, d.shape, d.motion)
            seed = copy.productName.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        }

        var radius: CGFloat { shape == "sharp" ? 0 : shape == "round" ? 64 : 28 }
        /// 글씨 느낌마다 굵기만 다르다. 기본 폰트가 없는 Mac에서는 Apple SD 산돌고딕 Neo를 쓴다.
        func font(_ size: CGFloat) -> NSFont {
            let (face, spare) = switch type {
            case "elegant": ("Medium", "Medium")
            case "modern": ("SemiBold", "SemiBold")
            case "friendly": ("ExtraBold", "ExtraBold")
            default: ("Black", "Heavy")
            }
            return NSFont(name: "\(Settings.defaultFont)-\(face)", size: size) ?? NSFont(name: "AppleSDGothicNeo-\(spare)", size: size) ?? .systemFont(ofSize: size, weight: .heavy)
        }
        /// 강조한 낱말에 색 상자를 까는지, 색만 바꾸는지.
        var boxed: Bool { type == "impact" || type == "friendly" }
    }

    /// 따로 움직이는 글자 조각.
    struct Piece {
        let image: CGImage
        let frame: CGRect          // 위에서부터 잰 좌표
        let delay: Double
        var angle: CGFloat = 0
    }

    enum Mask { case none, rounded(CGFloat), circle, slant }
    enum Cut { case none, fade }

    /// 사진 위 글자가 잘 보이게 까는 막. solid는 화면 끝에서부터 진하기를 그대로 유지할 길이다.
    struct Veil { let bottom: Bool, light: Bool, strength: CGFloat, solid: CGFloat? }

    struct Scene {
        let start: Double, duration: Double
        let background: RGB
        var footage: Footage?
        let frame: CGRect          // 사진 자리. 위에서부터 잰 좌표
        let mask: Mask
        /// 멈춘 사진에 다가가는 정도. 음수면 멀어진다.
        let push: CGFloat
        let veil: Veil?
        let pieces: [Piece]
        let ribbons: [(CGImage, RGB)]
        let cut: Cut
        /// 머리 위 빈 배경의 높이(`clear`)와, 자막 자리를 만들려고 화면을 내리는 높이(`drop`).
        var clear: CGFloat = 0, drop: CGFloat = 0
    }
}
