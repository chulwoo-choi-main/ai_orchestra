import AppKit

/// 사진을 보고 정해진 형식으로 답하는 AI들. 앞의 AI가 한도가 찼거나 답하지 못하면 다음 AI가 이어받는다.
enum Assistant: String, CaseIterable {
    case codex = "코덱스", claude = "클로드", gemini = "안티그래비티"

    struct Failure: LocalizedError {
        enum Kind { case quota, login, missing, offline, other }
        let kind: Kind, text: String
        var errorDescription: String? { text }
    }

    /// 모두 실패했을 때. `canLogin`이면 클로드에 로그인해서 이어 갈 수 있다.
    struct Exhausted: LocalizedError {
        let failures: [(Assistant, Failure)]
        var canLogin: Bool { failures.contains { $0.0 == .claude && $0.1.kind == .login } }
        var errorDescription: String? {
            let reasons = failures.filter { $0.1.kind != .missing && !($0.0 == .claude && $0.1.kind == .login) }.map(\.1.text).joined(separator: "\n")
            if canLogin { return reasons + "\n\n클로드에 한 번 로그인하면 클로드가 이어서 만들어요. 로그인한 뒤 [다시 시도]를 눌러 주세요." }
            return (reasons.isEmpty ? "쓸 수 있는 AI가 없어요. 코덱스, 클로드, 안티그래비티 중 하나를 설치하고 로그인해 주세요." : reasons) + "\n\nAI 없이 만들 수도 있어요."
        }
    }

    // MARK: 차례 정하기

    /// 한도가 찬 AI를 잠시 기억해 두고, 질문마다 다시 기다리지 않게 한다.
    private final class Memory: @unchecked Sendable {
        private let lock = NSLock()
        private var full: [Assistant: Date] = [:], last = Assistant.codex
        var latest: Assistant { get { lock.withLock { last } } set { lock.withLock { last = newValue } } }
        func block(_ ai: Assistant) { lock.withLock { full[ai] = Date() + Settings.quotaRest } }
        var ready: [Assistant] {
            lock.withLock {
                let open = Assistant.allCases.filter { (full[$0] ?? .distantPast) < Date() }
                return open.isEmpty ? Assistant.allCases : open
            }
        }
    }
    private static let memory = Memory()

    /// 코덱스 대신 다른 AI가 답했으면 판매자에게 알리는 말.
    static var note: String? { memory.latest == .codex ? nil : "코덱스를 쓸 수 없어 이번 문구는 \(memory.latest.rawValue)가 썼어요." }

    static func ask<T: Decodable>(_ prompt: String, schema: String, photos: [CGImage], effort: String = "low", side: CGFloat = 1024) async throws -> T {
        var failures: [(Assistant, Failure)] = []
        for ai in memory.ready {
            try Task.checkCancellation()
            do {
                let data = try await ai.answer(prompt, schema: schema, photos: photos, effort: effort, side: side)
                guard let value = try? JSONDecoder().decode(T.self, from: data) else { throw Failure(kind: .other, text: "\(ai.rawValue)의 답을 읽지 못했어요. 다시 시도해 주세요.") }
                memory.latest = ai
                if ai != .codex { CommandLog.note("[\(ai.rawValue)가 답함]") }
                return value
            } catch is CancellationError { throw CancellationError() } catch {
                let failure = error as? Failure ?? Failure(kind: .other, text: error.localizedDescription)
                if failure.kind == .quota { memory.block(ai) }
                // 인터넷이 끊겼으면 다른 AI도 쓸 수 없다.
                if failure.kind == .offline { throw failure }
                CommandLog.note("[\(ai.rawValue) 실패] \(failure.text)")
                failures.append((ai, failure))
            }
        }
        throw Exhausted(failures: failures)
    }

    private func answer(_ prompt: String, schema: String, photos: [CGImage], effort: String, side: CGFloat) async throws -> Data {
        // 사진이 많으면 전체 크기가 늘지 않게 한 장씩 줄여 보낸다.
        let shown = photos.prefix(Settings.aiMaxPhotos), side = side * min(1, (CGFloat(Settings.aiLargePhotos) / CGFloat(max(1, shown.count))).squareRoot())
        let pictures = shown.compactMap { $0.fitted(maxSide: side)?.jpeg(quality: 0.85) }
        return try await Tool.withFolder { dir in
            switch self {
            case .codex: try await Self.codex(prompt, schema, pictures, effort, dir)
            case .claude: try await Self.claude(prompt, schema: schema, pictures: pictures, effort: effort, in: dir)
            case .gemini: try await Self.gemini(prompt, schema, pictures, effort, dir)
            }
        }
    }

    static func save(_ pictures: [Data], in dir: URL) throws -> [String] {
        try pictures.enumerated().map { i, data in
            let url = dir.appendingPathComponent("photo\(i + 1).jpg")
            try data.write(to: url)
            return url.path
        }
    }

    // MARK: 실패한 까닭

    static func explain(_ log: String, _ ai: Assistant) -> Failure {
        let text = log.lowercased(), name = ai.rawValue
        func has(_ words: String...) -> Bool { words.contains { text.contains($0) } }
        if has("usage limit", "rate limit", "rate_limit", "quota", "429", "hit your limit", "limit reached", "session limit", "weekly limit") { return Failure(kind: .quota, text: "\(name) 사용 한도를 다 썼어요.") }
        if has("401", "not logged in", "unauthorized", "please log in", "codex login", "/login", "authentication") { return Failure(kind: .login, text: "\(name)에 로그인되어 있지 않아요.") }
        if has("dns", "error sending request", "stream disconnected", "connection", "network", "enotfound") { return Failure(kind: .offline, text: "인터넷에 연결하지 못했어요. 연결을 확인하고 다시 시도해 주세요.") }
        let last = log.components(separatedBy: .newlines).last { $0.localizedCaseInsensitiveContains("error") } ?? "자세한 이유는 알 수 없어요."
        return Failure(kind: .other, text: "\(name)가 답하지 못했어요. \(last.prefix(200))")
    }
}
