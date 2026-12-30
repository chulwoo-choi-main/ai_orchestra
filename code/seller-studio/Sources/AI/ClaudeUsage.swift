import Foundation

/// 클로드의 남은 한도 읽기.
extension AIUsage {
    static func claude(_ dir: URL) async throws -> [Limit] {
        guard let exe = Assistant.claudeProgram else { throw missing(.claude) }
        let result = try await Tool.run(exe, ["-p", "/usage", "--output-format", "json", "--safe-mode", "--strict-mcp-config", "--no-session-persistence"], in: dir, timeout: Settings.usageTimeout, name: "클로드")
        struct Reply: Decodable { let result: String }
        guard let text = (try? JSONDecoder().decode(Reply.self, from: Data(result.output.utf8)))?.result else { throw Assistant.explain(result.log, .claude) }
        let limits = claudeLimits(text)
        // 구독으로 로그인하지 않았으면 한도 대신 쓴 비용만 알려 준다.
        if limits.isEmpty { throw text.hasPrefix("Estimated cost") ? login(.claude) : Assistant.explain(text, .claude) }
        return limits
    }

    /// "Current week (all models): 50% used · day 6 of 7 · resets Dec 31 at 10pm (Asia/Seoul)" 같은 줄을 읽는다.
    static func claudeLimits(_ text: String, now: Date = Date()) -> [Limit] {
        text.components(separatedBy: .newlines).compactMap { line in
            guard let found = line.firstMatch(of: #/^Current (session|week)(?: \((.+?)\))?: (\d+)% used/#), let used = Double(found.output.3) else { return nil }
            let model = found.output.2.map(String.init) ?? "all models"
            let span = found.output.1 == "session" ? "5시간" : model == "all models" ? "1주일" : "1주일 \(model.replacingOccurrences(of: " only", with: ""))"
            let reset = line.firstMatch(of: #/resets (.+?) \(([^)]+)\)/#).flatMap { date(String($0.output.1), zone: String($0.output.2), now: now) }
            return Limit(span: span, left: left(used: used), reset: reset)
        }
    }

    /// "Dec 31 at 10pm"이나 "1:30pm". 해가 적혀 있지 않으므로 지금부터 가장 가까운 앞날로 본다.
    private static func date(_ text: String, zone: String, now: Date) -> Date? {
        guard let found = text.firstMatch(of: #/^(?:([A-Z][a-z]{2}) (\d+)(?: at |, ))?(\d+)(?::(\d+))?(am|pm)$/#), let hour = Int(found.output.3) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone) ?? .current
        var parts = DateComponents(hour: hour % 12 + (found.output.5 == "pm" ? 12 : 0), minute: found.output.4.flatMap { Int($0) } ?? 0)
        if let name = found.output.1, let day = found.output.2.flatMap({ Int($0) }) {
            guard let month = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"].firstIndex(of: String(name)) else { return nil }
            (parts.month, parts.day) = (month + 1, day)
        }
        // 방금 채워진 때가 내년으로 넘어가지 않게 조금 앞에서부터 찾는다.
        return calendar.nextDate(after: now.addingTimeInterval(-3600), matching: parts, matchingPolicy: .nextTime)
    }
}
