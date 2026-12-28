import AVFoundation

/// 목소리 미리 듣기. 앱에 담아 둔 소리를 고른 빠르기로 들려준다.
@MainActor
final class VoicePreview: NSObject, ObservableObject, AVAudioPlayerDelegate {
    /// 지금 나오는 목소리
    @Published private(set) var playing: String?
    private var player: AVAudioPlayer?

    static func file(_ id: String) -> URL? { Bundle.main.url(forResource: id, withExtension: "m4a", subdirectory: "voices") }

    /// 나오고 있으면 멈추고, 아니면 처음부터 들려준다.
    func toggle(_ id: String, speed: Double) {
        let same = playing == id
        stop()
        guard !same, let url = Self.file(id), let player = try? AVAudioPlayer(contentsOf: url) else { return }
        player.enableRate = true
        player.rate = Float(speed / Settings.voiceSpeed)
        player.delegate = self
        guard player.play() else { return }
        self.player = player
        playing = id
    }

    func change(speed: Double) { player?.rate = Float(speed / Settings.voiceSpeed) }

    func stop() {
        player?.stop()
        player = nil
        playing = nil
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let done = ObjectIdentifier(player)
        Task { @MainActor in if let now = self.player, ObjectIdentifier(now) == done { stop() } }
    }
}
