import AppKit
import AVFoundation

/// 사진과 문구로 1080x1920 세로 영상을 만든다. 색, 글씨, 배치, 움직임은 상품마다 다르다.
enum ShortsRenderer {
    static let width = 1080, height = 1920, fps = 30
    static let transition = 0.45
    static let W = CGFloat(width), H = CGFloat(height)

    /// 이미지가 들어가는 구성과 알맞은 가로세로 비율.
    static let imageLayouts: [String: CGFloat] = ["full": 0.5625, "bottom": 0.5625, "sticker": 0.5625, "split": 1, "card": 0.8, "circle": 1]
    static let layouts = ["full", "bottom", "sticker", "split", "card", "circle", "type", "band"]

    /// 앱 버튼에 가리지 않는 글자 영역. y는 위에서부터 잰 값.
    static let textX: CGFloat = 80, textWidth: CGFloat = 860, safeTop: CGFloat = 220, safeBottom: CGFloat = 1510

    /// 영상 전체에 쓰는 모양.
    struct Look {
        let page: RGB, accent: RGB, pop: RGB
        let type: String, shape: String, motion: String
        let seed: Int
        var radius: CGFloat { shape == "sharp" ? 0 : shape == "round" ? 64 : 28 }
        var font: String {
            switch type {
            case "elegant": "AppleMyungjo"
            case "modern": "AppleSDGothicNeo-SemiBold"
            case "friendly": "AppleSDGothicNeo-ExtraBold"
            default: "AppleSDGothicNeo-Heavy"
            }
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
        var still = false
    }

    enum Mask { case none, rounded(CGFloat, tilt: CGFloat), circle, slant }
    enum Cut { case none, up, left, fade, wipe, iris, zoom }

    /// 사진 위 글자가 잘 보이게 까는 막. solid는 화면 끝에서부터 진하기를 그대로 유지할 길이다.
    struct Veil { let bottom: Bool, light: Bool, strength: CGFloat, solid: CGFloat? }

    struct Scene {
        let start: Double, duration: Double
        let background: RGB
        let photo: CGImage?
        let frame: CGRect          // 사진 자리. 위에서부터 잰 좌표
        let mask: Mask
        let zoom: (from: CGFloat, to: CGFloat)
        let focus: (from: CGPoint, to: CGPoint)
        let veil: Veil?
        let pieces: [Piece]
        let ribbons: [(CGImage, RGB)]
        let cut: Cut
    }

    static func render(copy: ShortsCopy, images: [String: Asset], voice: Voice?, music: Bool,
                       to url: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        let voices = try await Audio.speak(copy.scenes.map { voice == nil ? "" : $0.narration }, voice: voice ?? Voice())
        progress(0)
        let d = copy.design
        let accent = RGB(hex: d.accent) ?? .ink
        let look = Look(page: RGB(hex: d.background) ?? .white, accent: accent, pop: RGB(hex: d.pop) ?? accent.mixed(.white, 0.7),
                        type: d.type, shape: d.shape, motion: d.motion, seed: copy.productName.unicodeScalars.reduce(0) { $0 + Int($1.value) })
        var scenes: [Scene] = [], tracks: [(at: Double, samples: [Float])] = []
        var time = 0.0
        for (i, scene) in copy.scenes.enumerated() {
            let reading = min(4.2, max(2.2, 1.3 + Double(scene.caption.count + scene.sub.count) * 0.08))
            let isLast = i == copy.scenes.count - 1
            var duration = max(reading, Double(voices[i].count) / Audio.rate + 0.55) + (isLast ? 1.1 : 0)
            if let guide = scene.guide { duration = guide.seconds * stretch(copy.scenes, voices, at: i) }
            scenes.append(try makeScene(scene, copy: copy, asset: images["\(i)"], voiced: !voices[i].isEmpty, index: i, isLast: isLast, look: look, start: time, duration: duration))
            tracks.append((time + 0.3, voices[i]))
            time += duration
        }
        let audio = Audio.mix(seconds: time, voices: tracks, music: music, mood: d.type)
        try await write(scenes: scenes, look: look, seconds: time, audio: audio, to: url, progress: progress)
    }

    /// 참고영상의 장면 길이를 지키되, 한 문장이 덮는 장면들보다 음성이 길면 그 장면들만 같은 비율로 늘린다.
    private static func stretch(_ scenes: [ShortsCopy.Scene], _ voices: [[Float]], at i: Int) -> Double {
        guard let first = (0...i).last(where: { !voices[$0].isEmpty }) else { return 1 }
        let end = (i + 1..<scenes.count).first { !voices[$0].isEmpty } ?? scenes.count
        let room = scenes[first..<end].reduce(0) { $0 + ($1.guide?.seconds ?? 0) }
        return max(1, (Double(voices[first].count) / Audio.rate + (end == scenes.count ? 0.8 : 0.4)) / max(0.1, room))
    }
}
