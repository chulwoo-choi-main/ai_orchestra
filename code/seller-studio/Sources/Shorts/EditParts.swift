import CoreGraphics
import Foundation

/// 만든 숏폼을 캡컷 같은 편집 앱에서 고칠 수 있게 나눈 재료. 장면은 글씨 없이, 음성, 배경음악, 자막은 따로 저장한다.
struct EditParts: @unchecked Sendable {
    typealias Caption = (start: Double, end: Double, text: String)
    let scenes: [ShortsRenderer.Scene], look: ShortsRenderer.Look, seconds: Double
    let voices: [(at: Double, samples: [Float])], music: Bool, captions: [Caption]

    init(_ reel: ShortsRenderer.Reel, look: ShortsRenderer.Look, music: Bool) {
        (scenes, self.look, seconds, voices, self.music) = (reel.scenes, look, reel.seconds, reel.tracks, music)
        captions = zip(reel.scenes, reel.copy.scenes).compactMap { scene, copy in
            let lines = [copy.caption, copy.sub].map { $0.replacingOccurrences(of: "*", with: "").replacingOccurrences(of: "\n", with: " ").trimmed }.filter { !$0.isEmpty }
            return lines.isEmpty ? nil : (scene.start, scene.start + scene.duration, lines.joined(separator: "\n"))
        }
    }

    /// `results/숏폼/딸기_…`의 재료는 `results/캡컷/딸기_…`에 둔다. 이름이 같아서 어느 숏폼의 것인지 알 수 있다.
    static func folder(for short: URL) -> URL {
        short.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("캡컷").appendingPathComponent(short.lastPathComponent)
    }

    /// 캡컷 폴더에 저장하고 그 폴더를 돌려준다. 이미 만들었으면 다시 만들지 않는다.
    func save(for short: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let files = FileManager.default, folder = Self.folder(for: short)
        if files.fileExists(atPath: folder.path) { return folder }
        // 다 만든 뒤에 옮긴다. 취소하거나 실패해도 만들다 만 폴더가 남지 않는다.
        let work = files.temporaryDirectory.appendingPathComponent("seller-edit-\(UUID().uuidString)")
        try files.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: work) }
        for (i, scene) in scenes.enumerated() {
            try await ShortsRenderer.write(scenes: [scene.bare], look: look, seconds: length(scene), audio: [], to: work.appendingPathComponent(String(format: "장면 %02d.mp4", i + 1))) {
                progress((Double(i) + $0) / Double(scenes.count))
            }
        }
        try saveSound(in: work)
        try Self.srt(captions).write(to: work.appendingPathComponent("자막.srt"), atomically: true, encoding: .utf8)
        try Self.guide.write(to: work.appendingPathComponent("사용 방법.txt"), atomically: true, encoding: .utf8)
        try Task.checkCancellation()
        // 영상을 저장할 때 맥이 잠깐 만드는 임시 파일은 넣지 않는다.
        for file in try files.contentsOfDirectory(at: work, includingPropertiesForKeys: nil) where !["mp4", "m4a", "srt", "txt"].contains(file.pathExtension) { try? files.removeItem(at: file) }
        try files.createDirectory(at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
        try files.moveItem(at: work, to: folder)
        return folder
    }

    /// 장면을 이어 붙였을 때 음성, 자막과 어긋나지 않게 완성 영상의 프레임 자리에 맞춘 길이.
    private func length(_ scene: ShortsRenderer.Scene) -> Double {
        let fps = Double(ShortsRenderer.fps)
        return (((scene.start + scene.duration) * fps).rounded() - (scene.start * fps).rounded()) / fps
    }

    /// 소리 크기는 완성 영상과 같게 한다.
    private func saveSound(in folder: URL) throws {
        let hasVoice = voices.contains { !$0.samples.isEmpty }
        if hasVoice { try Audio.save(Audio.mix(seconds: seconds, voices: voices, music: false, mood: look.type), to: folder.appendingPathComponent("음성.m4a")) }
        guard music else { return }
        let sound = Audio.music(seconds: seconds, mood: look.type), peak = sound.map(abs).max() ?? 0
        if peak > 0 { try Audio.save(sound, to: folder.appendingPathComponent("배경음악.m4a"), peak: min(0.95, peak * Audio.musicLevel(hasVoice: hasVoice))) }
    }

    static func srt(_ captions: [Caption]) -> String {
        func time(_ seconds: Double) -> String {
            let ms = Int((seconds * 1000).rounded())
            return String(format: "%02d:%02d:%02d,%03d", ms / 3_600_000, ms / 60_000 % 60, ms / 1000 % 60, ms % 1000)
        }
        return captions.enumerated().map { "\($0.offset + 1)\n\(time($0.element.start)) --> \(time($0.element.end))\n\($0.element.text)\n" }.joined(separator: "\n")
    }

    private static let guide = """
    캡컷에서 편집하기

    1. 캡컷에서 새 프로젝트를 만들고 화면 비율을 9:16으로 고릅니다.
    2. 이 폴더의 '장면' 영상을 모두 가져와 번호 순서대로 타임라인에 놓습니다.
    3. '음성'과 '배경음악'을 장면 아래에 놓고 시작을 맨 앞에 맞춥니다.
    4. 캡션(Captions) > 캡션 추가(Add captions) > 파일 가져오기(Import file)에서 '자막.srt'를 고릅니다. 메뉴 이름은 캡컷 버전에 따라 다를 수 있습니다.
    5. 글꼴, 색, 효과를 고친 뒤 내보냅니다.

    - 장면의 순서나 길이를 바꾸면 음성과 자막의 자리도 함께 옮겨 주세요.
    - 캡컷의 글꼴, 음악, 효과 중에는 유료이거나 광고에 쓸 수 없는 것이 있습니다. 쓰기 전에 캡컷에서 확인해 주세요.
    - 올릴 때 '숏폼' 폴더에 있는 '업로드 문구.txt'의 AI 안내 문구는 지우지 마세요.
    """
}

private extension ShortsRenderer.Scene {
    /// 글씨와, 글씨를 돋보이게 하는 막을 뺀 장면. 처음이 0초다.
    var bare: Self { .init(start: 0, duration: duration, background: background, footage: footage, frame: frame, mask: mask, push: push, veil: nil, pieces: [], ribbons: [], cut: .none) }
}
