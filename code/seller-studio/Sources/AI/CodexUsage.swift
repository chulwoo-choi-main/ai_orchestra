import Foundation

/// 코덱스의 남은 한도 읽기.
extension AIUsage {
    static func codex(_ dir: URL) async throws -> [Limit] {
        guard let exe = Tool.find(Settings.codexPaths) else { throw missing(.codex) }
        struct Reply: Decodable {
            struct Window: Decodable { let usedPercent: Double; let windowDurationMins: Int?; let resetsAt: Double? }
            struct Limits: Decodable { let primary: Window?, secondary: Window? }
            struct Body: Decodable { let rateLimits: Limits }
            struct Problem: Decodable { let message: String }
            let result: Body?, error: Problem?
        }
        let line = try await Tool.converse(exe, ["app-server"], in: dir, lines: [
            #"{"id":1,"method":"initialize","params":{"clientInfo":{"name":"seller-studio","version":"1.0"}}}"#,
            #"{"method":"initialized"}"#, #"{"id":2,"method":"account/rateLimits/read"}"#,
        ], timeout: Settings.usageTimeout, name: "코덱스") { line in
            (try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])?["id"] as? Int == 2
        }
        let reply = try JSONDecoder().decode(Reply.self, from: Data(line.utf8))
        if let error = reply.error {
            // "authentication required to read rate limits"라고 답해서, 한도 문제로 읽히지 않게 먼저 가려낸다.
            if error.message.contains("authentication") { throw login(.codex) }
            throw Assistant.explain(error.message, .codex)
        }
        return [reply.result?.rateLimits.primary, reply.result?.rateLimits.secondary].compactMap { $0 }.map {
            Limit(span: span(minutes: $0.windowDurationMins), left: left(used: $0.usedPercent), reset: $0.resetsAt.map { Date(timeIntervalSince1970: $0) })
        }
    }

    private static func span(minutes: Int?) -> String {
        guard let minutes, minutes > 0 else { return "한도" }
        return minutes == 10080 ? "1주일" : minutes >= 1440 ? "\(minutes / 1440)일" : "\(max(1, minutes / 60))시간"
    }
}
