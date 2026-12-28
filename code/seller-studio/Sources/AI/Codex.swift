import Foundation

extension Assistant {
    // MARK: 코덱스

    static func codex(_ prompt: String, _ schema: String, _ pictures: [Data], _ effort: String, _ dir: URL) async throws -> Data {
        guard let exe = Tool.find(Settings.codexPaths) else {
            throw Failure(kind: .missing, text: "코덱스가 설치되어 있지 않아요.")
        }
        let images = try save(pictures, in: dir).flatMap { ["-i", $0] }
        let schemaFile = dir.appendingPathComponent("schema.json"), answer = dir.appendingPathComponent("answer.json")
        try schema.write(to: schemaFile, atomically: true, encoding: .utf8)
        // nil은 코덱스의 기본 모델이다.
        for model in Settings.codexModels.map(Optional.some) + [nil] {
            try? FileManager.default.removeItem(at: answer)
            var args = ["exec"] + images
            if let model { args += ["-m", model] }
            args += ["-c", "model_reasoning_effort=\(effort)", "--ephemeral", "--skip-git-repo-check", "--sandbox", "read-only",
                     "--output-schema", schemaFile.path, "-C", dir.path, "-o", answer.path, "-"]
            let result = try await Tool.run(exe, args, in: dir, input: prompt, timeout: Settings.answerTimeout, name: "코덱스")
            if result.status == 0, let data = try? Data(contentsOf: answer) { return data }
            if result.log.contains("model_not_found") || result.log.contains("is not supported when using Codex") { continue }
            throw explain(result.log, .codex)
        }
        throw Failure(kind: .other, text: "이 계정에서 쓸 수 있는 코덱스 모델을 찾지 못했어요. 코덱스를 업데이트해 주세요.")
    }
}
