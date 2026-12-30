import Foundation

/// 안티그래비티의 남은 한도 읽기.
extension AIUsage {
    static func gemini(_ dir: URL) async throws -> [Limit] {
        guard let exe = Tool.find(Settings.antigravityPaths) else { throw missing(.gemini) }
        let result = try await Tool.run(exe, ["--print-timeout", "\(Int(Settings.usageTimeout) - 5)s", "--output-format", "json", "-p", "/usage"], in: dir, timeout: Settings.usageTimeout, name: "안티그래비티")
        struct Reply: Decodable {
            struct Bucket: Decodable { let window: String?, remaining_fraction: Double?, reset_time: String? }
            struct Group: Decodable { let name: String, buckets: [Bucket] }
            struct Body: Decodable { let groups: [Group] }
            struct Command: Decodable { let data: Body }
            let command: Command
        }
        guard let groups = (try? JSONDecoder().decode(Reply.self, from: Data(result.output.utf8)))?.command.data.groups else { throw Assistant.explain(result.log, .gemini) }
        return groups.flatMap { group in
            group.buckets.compactMap { bucket in
                guard let fraction = bucket.remaining_fraction else { return nil }
                let span = switch bucket.window { case "weekly": "1주일"; case "5h": "5시간"; default: "한도" }
                let name = groups.count > 1 ? " " + group.name.replacingOccurrences(of: " Models", with: "") : ""
                return Limit(span: span + name, left: left(used: 100 - fraction * 100), reset: bucket.reset_time.flatMap { try? Date($0, strategy: .iso8601) })
            }
        }
    }
}
