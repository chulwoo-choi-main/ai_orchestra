import Foundation

/// 웹 검색.
enum WebSearch {
    /// 웹에서 찾아 정해진 형식으로 답하게 한다. 안티그래비티가 안 되면 클로드가 찾는다. 클로드도 안 되면 안티그래비티의 까닭을 알린다.
    static func search<T: Decodable>(_ prompt: String, schema: String, valid: @escaping (T) -> Bool) async throws -> T {
        do {
            let report: T = try await searchByGemini(prompt, schema: schema)
            guard valid(report) else { throw AppError("검색 결과를 읽지 못했어요") }
            return report
        } catch let reason {
            if reason is CancellationError { throw reason }
            do {
                let report: T = try await searchByClaude(prompt, schema: schema)
                if valid(report) { return report }
            } catch is CancellationError { throw CancellationError() } catch { CommandLog.note("[클로드 검색 실패] \(error.localizedDescription)") }
            throw reason
        }
    }

    static func searchByGemini<T: Decodable>(_ prompt: String, schema: String) async throws -> T {
        try await Tool.withFolder { dir in
            let file = dir.appendingPathComponent("schema.json")
            try schema.write(to: file, atomically: true, encoding: .utf8)
            let output = try await Antigravity.run(["--effort", "low", "--json-schema", file.path, "-p", prompt], in: dir, timeout: Settings.searchTimeout)
            guard let root = try? JSONSerialization.jsonObject(with: Data(output.utf8)) as? [String: Any],
                  let value = root["structured_output"], JSONSerialization.isValidJSONObject(value),
                  let data = try? JSONSerialization.data(withJSONObject: value), let report = try? JSONDecoder().decode(T.self, from: data) else { throw AppError("검색 결과를 읽지 못했어요") }
            return report
        }
    }

    static func searchByClaude<T: Decodable>(_ prompt: String, schema: String) async throws -> T {
        try await Tool.withFolder { dir in
            try JSONDecoder().decode(T.self, from: try await Assistant.claude(prompt, schema: schema, pictures: [], effort: "low", search: true, in: dir))
        }
    }
}
