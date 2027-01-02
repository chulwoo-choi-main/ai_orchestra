import Foundation

/// 음성 안내의 목소리와 빠르기.
struct Voice: Equatable, Sendable {
    var id = Settings.voiceName
    var speed = Settings.voiceSpeed

    static let speeds = 0.8...1.3

    /// 고를 수 있는 목소리. `isNatural`이면 VoxCPM2가, 아니면 Supertonic 3가 읽는다.
    struct Kind: Identifiable, Sendable { let id: String, name: String, use: String; var isNatural = false; var person: String { id.hasPrefix("F") ? "여자" : "남자" } }
    /// 글로 쓴 설명만 보고 AI가 지어낸 목소리다. `tools/voices/natural`에 기준 소리가 있다.
    static let natural = [
        Kind(id: "F6", name: "친구 같은", use: "친구에게 추천하듯 편하게", isNatural: true), Kind(id: "F7", name: "조곤조곤한", use: "브이로그처럼 차분하게", isNatural: true),
        Kind(id: "F8", name: "생생한", use: "밝고 빠른 광고", isNatural: true), Kind(id: "M6", name: "편안한", use: "리뷰하듯 느긋하게", isNatural: true),
    ]
    /// 이름은 제작사 Supertone이 적은 목소리 설명을 짧게 옮긴 것이다.
    static let clear = [
        Kind(id: "F1", name: "차분한", use: "안정감 있는 설명"), Kind(id: "F2", name: "밝은", use: "재미있는 광고"),
        Kind(id: "F3", name: "또렷한", use: "아나운서 같은 광고"), Kind(id: "F4", name: "당당한", use: "새 상품 소개"),
        Kind(id: "F5", name: "다정한", use: "부드러운 이야기"), Kind(id: "M1", name: "경쾌한", use: "활기찬 홍보"),
        Kind(id: "M2", name: "묵직한", use: "진지한 안내"), Kind(id: "M3", name: "믿음직한", use: "신뢰를 주는 소개"),
        Kind(id: "M4", name: "친근한", use: "쉬운 설명"), Kind(id: "M5", name: "따뜻한", use: "편안한 이야기"),
    ]
    static let kinds = natural + clear
    var kind: Kind { Self.kinds.first { $0.id == id } ?? Self.kinds[0] }

    /// 미리 듣기에서 읽는 말.
    static let sample = "아침마다 들고 나가는 가방, 가벼우면 하루가 달라져요. 오늘부터 편하게 써 보세요."

    // MARK: 고른 값 기억하기

    static var saved: Voice {
        let store = UserDefaults.standard
        var voice = Voice()
        if let id = store.string(forKey: "voiceName"), kinds.contains(where: { $0.id == id }) { voice.id = id }
        if let speed = store.object(forKey: "voiceSpeed") as? Double, speeds.contains(speed) { voice.speed = speed }
        return voice
    }
    func save() {
        UserDefaults.standard.set(id, forKey: "voiceName")
        UserDefaults.standard.set(speed, forKey: "voiceSpeed")
    }
}
