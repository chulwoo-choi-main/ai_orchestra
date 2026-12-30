import Foundation

/// 쇼핑몰의 robots.txt. 모든 프로그램(`*`)에 막은 곳은 열지 않는다.
actor Robots {
    static let shared = Robots()
    private var rules: [String: [(allow: Bool, path: String)]] = [:]

    func allows(_ url: URL) async -> Bool {
        guard let host = url.host(), let scheme = url.scheme else { return false }
        if rules[host] == nil {
            let request = URLRequest(url: URL(string: "\(scheme)://\(host)/robots.txt")!, timeoutInterval: 8)
            let reply = try? await ShopPage.session.data(for: request)
            // 파일이 없으면(4xx) 막지 않은 것이다. 답이 없거나 서버 오류면 알 수 없으므로 열지 않고, 다음에 다시 확인한다.
            guard let reply, let status = (reply.1 as? HTTPURLResponse)?.statusCode, status == 200 || (400..<500).contains(status) else { return false }
            rules[host] = status == 200 ? Self.read(String(decoding: reply.0.prefix(500_000), as: UTF8.self)) : []
        }
        let path = url.path(percentEncoded: true) + (url.query().map { "?\($0)" } ?? "")
        return Self.allows(path.isEmpty ? "/" : path, rules[host] ?? [])
    }

    static func read(_ text: String) -> [(allow: Bool, path: String)] {
        var rules: [(Bool, String)] = [], ours = false, naming = false
        for line in text.components(separatedBy: .newlines) {
            let parts = line.prefix { $0 != "#" }.split(separator: ":", maxSplits: 1).map { String($0).trimmed }
            guard let key = parts.first?.lowercased(), !key.isEmpty else { continue }
            let value = parts.count > 1 ? parts[1] : ""
            if key == "user-agent" {
                if !naming { ours = false }
                naming = true
                if value == "*" || value.lowercased() == "sellerstudio" { ours = true }
            } else {
                naming = false
                if ours, key == "allow" || key == "disallow", !value.isEmpty { rules.append((key == "allow", value)) }
            }
        }
        return rules
    }

    /// 가장 길게 맞는 규칙을 따른다. 길이가 같으면 허락하는 쪽을 따른다.
    static func allows(_ path: String, _ rules: [(allow: Bool, path: String)]) -> Bool {
        let hits = rules.filter { rule in
            var pattern = NSRegularExpression.escapedPattern(for: rule.path).replacingOccurrences(of: "\\*", with: ".*")
            if pattern.hasSuffix("\\$") { pattern = String(pattern.dropLast(2)) + "$" }
            return path.range(of: "^" + pattern, options: .regularExpression) != nil
        }
        return hits.max { ($0.path.count, $0.allow ? 1 : 0) < ($1.path.count, $1.allow ? 1 : 0) }?.allow ?? true
    }
}
