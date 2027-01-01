import CoreGraphics
import Foundation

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
    /// 머리 위에 붙이는 짧은 자막은 자리가 좁아 조금 더 위에서 시작한다.
    static let stickerTop: CGFloat = 170

    /// 음성을 녹음하고, 장면을 준비하고, 필요하면 동영상을 만들어 넣은 뒤 파일로 저장한다.
    static func render(copy: ShortsCopy, images: [String: Asset], voice: Voice?, music: Bool, motion: Bool,
                       to url: URL, step: @escaping @Sendable (String) -> Void, progress: @escaping @Sendable (Double) -> Void) async throws -> (moved: Bool, notes: [String], parts: EditParts) {
        let speak = { try await Audio.speak(copy.scenes.map { voice == nil ? "" : $0.narration }, voice: voice ?? Voice()) }
        let voices = voice == nil ? try await speak() : try await WorkLog.step("광고 음성 녹음", speak)
        let look = Look(copy)
        var reel = Reel(copy, images: images, voices: voices, look: look, motion: motion)
        let audio = Audio.mix(seconds: reel.seconds, voices: reel.tracks, music: music, mood: look.type)
        let notes = try await reel.animate(step)
        progress(0)
        let made = reel
        try await WorkLog.step("영상 만들기") { try await write(scenes: made.scenes, look: look, seconds: made.seconds, audio: audio, to: url, progress: progress) }
        return (made.scenes.contains { $0.footage?.moves == true }, notes, EditParts(made, look: look, music: music))
    }
}
