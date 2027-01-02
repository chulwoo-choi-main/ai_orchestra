import Foundation

/// 이 맥에 설치해서 쓰는 AI. 사용 한도가 없어서 남은 양 대신 오늘 만든 수를 센다.
enum LocalAI: String, CaseIterable, Sendable {
    case image, video, voice

    var name: String { switch self { case .image: "이미지"; case .video: "동영상"; case .voice: "음성" } }
    var model: String { switch self { case .image: "FLUX.2"; case .video: "LTX-Video"; case .voice: "Supertonic, VoxCPM2" } }
    var isInstalled: Bool { switch self { case .image: ImageEngine.isInstalled; case .video: Motion.isInstalled; case .voice: Audio.Engine.clear.isInstalled || Audio.Engine.natural.isInstalled } }

    /// "오늘 12장"처럼 화면에 보여 줄 말.
    var today: String {
        guard isInstalled else { return "설치 안 됨" }
        let unit = switch self { case .image: "장"; case .video: "장면"; case .voice: "문장" }
        return "오늘 \(count)\(unit)"
    }

    // MARK: 세기

    /// 만든 수가 늘었다고 화면에 알린다.
    static let changed = Notification.Name("LocalAI.changed")

    private static let lock = NSLock()
    private var key: String { "used-\(rawValue)" }

    /// 날짜와 함께 적어 두고, 날이 바뀌면 0부터 다시 센다.
    private var count: Int {
        let saved = UserDefaults.standard.dictionary(forKey: key)
        return saved?["day"] as? String == Self.day ? saved?["count"] as? Int ?? 0 : 0
    }

    /// 만든 수를 더한다. 이미지와 음성을 함께 만들어도 빠지지 않게 한 번에 하나씩 적는다.
    func add(_ made: Int) {
        guard made > 0 else { return }
        Self.lock.withLock { UserDefaults.standard.set(["day": Self.day, "count": count + made] as [String: Any], forKey: key) }
        NotificationCenter.default.post(name: Self.changed, object: nil)
    }

    /// 이 맥의 시간으로 본 오늘.
    private static var day: String {
        let now = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return "\(now.year ?? 0)-\(now.month ?? 0)-\(now.day ?? 0)"
    }
}
