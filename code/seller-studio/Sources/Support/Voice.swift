import Foundation

/// 음성 안내의 목소리와 빠르기.
struct Voice: Equatable, Sendable {
    var id = Settings.voiceName
    var speed = Settings.voiceSpeed

    static let speeds = 0.8...1.3

    /// 고를 수 있는 목소리. 모두 글로 쓴 설명만 보고 AI가 지어낸 목소리이고, `tools/voices/reference`에 기준 소리가 있다.
    struct Kind: Identifiable, Sendable { let id: String, name: String, use: String; var person: String { id.hasPrefix("F") ? "여자" : "남자" } }
    static let kinds = [
        Kind(id: "F1", name: "친구 같은", use: "친구에게 추천하듯 편하게"), Kind(id: "F2", name: "조곤조곤한", use: "브이로그처럼 차분하게"),
        Kind(id: "F3", name: "생생한", use: "밝고 빠른 광고"), Kind(id: "F4", name: "세련된", use: "담백하고 자신 있게"),
        Kind(id: "M1", name: "편안한", use: "리뷰하듯 느긋하게"), Kind(id: "M2", name: "활기찬", use: "밝고 신나게 소개하듯"),
        Kind(id: "M3", name: "차분한", use: "낮고 부드럽게"), Kind(id: "M4", name: "믿음직한", use: "진솔하게 설명하듯"),
    ]
    var kind: Kind { Self.kinds.first { $0.id == id } ?? Self.kinds[0] }

    /// 미리 듣기에서 읽는 말.
    static let sample = "아침마다 들고 나가는 가방, 가벼우면 하루가 달라져요. 오늘부터 편하게 써 보세요."

    // MARK: 고른 값 기억하기

    static var saved: Voice {
        let store = UserDefaults.standard
        var voice = Voice()
        // 번호를 다시 매기기 전에 고른 목소리도 같은 목소리로 이어 쓴다.
        let renamed = ["F6": "F1", "F7": "F2", "F8": "F3", "M6": "M1"]
        if let old = store.string(forKey: "voiceName"), case let id = renamed[old] ?? old, kinds.contains(where: { $0.id == id }) { voice.id = id }
        if let speed = store.object(forKey: "voiceSpeed") as? Double, speeds.contains(speed) { voice.speed = speed }
        return voice
    }
    func save() {
        UserDefaults.standard.set(id, forKey: "voiceName")
        UserDefaults.standard.set(speed, forKey: "voiceSpeed")
    }
}
