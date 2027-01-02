import Foundation

/// 앱이 쓰는데 앱 안에 들어 있지 않은 것. 처음 켤 때 내려받아 설치한다.
enum SetupItem: String, CaseIterable, Identifiable, Sendable {
    // 작은 것부터 설치해서 큰 모델을 받는 동안에도 앱을 쓸 수 있게 한다.
    case fonts, claude, codex, antigravity, voice, voiceNatural = "voice-natural", image, video

    var id: String { rawValue }

    var name: String {
        switch self {
        case .fonts: "프리텐다드 폰트"
        case .claude: "클로드"
        case .codex: "코덱스"
        case .antigravity: "안티그래비티"
        case .voice: "음성 모델(또박또박)"
        case .voiceNatural: "음성 모델(말하듯)"
        case .image: "이미지 모델"
        case .video: "동영상 모델"
        }
    }

    var use: String {
        switch self {
        case .fonts: "상세페이지 글자 편집"
        case .claude, .codex, .antigravity: "문구 쓰기와 검사"
        case .voice, .voiceNatural: "숏폼 음성 안내"
        case .image: "연출 이미지와 제품 이미지"
        case .video: "숏폼 동영상 장면"
        }
    }

    /// 설치한 뒤 차지하는 크기(바이트). 진행률과 남은 공간을 셀 때 쓴다.
    var size: Int64 {
        let mega: Int64 = switch self { case .fonts: 60; case .claude: 250; case .codex: 400; case .antigravity: 320; case .voice: 620; case .voiceNatural: 3_900; case .image: 5_900; case .video: 10_300 }
        return mega * 1_000_000
    }

    /// 말하듯 읽는 음성, 이미지, 동영상 모델은 메모리가 16GB보다 작으면 돌릴 수 없다.
    var fits: Bool { ![.voiceNatural, .image, .video].contains(self) || ProcessInfo.processInfo.physicalMemory >= 16_000_000_000 }

    var isInstalled: Bool {
        switch self {
        case .fonts: Settings.fontFiles.allSatisfy { FileManager.default.fileExists(atPath: Self.home("Library/Fonts/\($0)-Regular.otf").path) }
        case .claude, .codex, .antigravity: assistant?.program != nil
        case .voice: Audio.Engine.clear.isInstalled
        case .voiceNatural: Audio.Engine.natural.isInstalled
        case .image: ImageEngine.isInstalled
        case .video: Motion.isInstalled
        }
    }

    var assistant: Assistant? { switch self { case .claude: .claude; case .codex: .codex; case .antigravity: .gemini; default: nil } }

    var script: (file: String, args: [String]) { assistant == nil ? ("install-\(rawValue)", []) : ("install-ai", [rawValue]) }

    /// 크기가 늘어나는 것을 보고 진행률을 세는 폴더. 작은 것은 세지 않는다.
    var folder: URL? { switch self { case .voice: Settings.voiceEngine; case .voiceNatural: Settings.voiceNatural; case .image: Settings.imageEngine; case .video: Settings.videoEngine; default: nil } }

    private static func home(_ path: String) -> URL { URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(path) }

    /// 이 맥에서 아직 설치해야 하는 것.
    static var missing: [SetupItem] { allCases.filter { $0.fits && !$0.isInstalled } }
}
