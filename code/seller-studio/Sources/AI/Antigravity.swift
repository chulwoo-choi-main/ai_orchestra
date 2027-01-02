import CoreGraphics
import Foundation

/// 안티그래비티 사용 한도를 다 쓴 경우.
struct QuotaError: LocalizedError {
    let wait: String
    var errorDescription: String? { "안티그래비티 사용 한도를 다 썼어요. \(wait)에 다시 쓸 수 있어요." }
}

extension Assistant {
    // MARK: 안티그래비티

    static func gemini(_ prompt: String, _ schema: String, _ pictures: [Data], _ effort: String, _ dir: URL) async throws -> Data {
        let paths = try save(pictures, in: dir), file = dir.appendingPathComponent("schema.json")
        try schema.write(to: file, atomically: true, encoding: .utf8)
        let first = paths.isEmpty ? "" : "먼저 다음 이미지 파일을 순서대로 열어 보세요. 아래에서 말하는 첨부 이미지입니다. 다른 파일은 읽지 마세요.\n\(paths.joined(separator: "\n"))\n\n"
        do {
            let output = try await Antigravity.run(["--effort", effort, "--json-schema", file.path, "-p", first + prompt], in: dir, timeout: Settings.answerTimeout)
            guard let root = try? JSONSerialization.jsonObject(with: Data(output.utf8)) as? [String: Any], let value = root["structured_output"], JSONSerialization.isValidJSONObject(value) else {
                throw Failure(kind: .other, text: "안티그래비티의 답을 읽지 못했어요.")
            }
            return try JSONSerialization.data(withJSONObject: value)
        } catch let error as QuotaError { throw Failure(kind: .quota, text: error.localizedDescription) }
    }
}

/// 안티그래비티 프로그램 실행. 문구, 웹 검색, 이미지가 함께 쓴다.
enum Antigravity {
    static func run(_ args: [String], in dir: URL, timeout: TimeInterval) async throws -> String {
        guard let agy = Tool.find(Settings.antigravityPaths) else {
            throw AppError("안티그래비티가 설치되어 있지 않아요")
        }
        let result = try await Tool.run(agy, ["--print-timeout", "\(Int(timeout) - 10)s", "--output-format", "json"] + args, in: dir, timeout: timeout, name: "안티그래비티")
        if result.log.localizedCaseInsensitiveContains("quota reached") || result.log.contains("RESOURCE_EXHAUSTED") {
            var wait = "한도가 다시 채워진 뒤"
            if let hours = result.log.firstMatch(of: #/Resets in (\d+)h/#).flatMap({ Int($0.output.1) }) {
                wait = hours >= 24 ? "약 \(hours / 24)일 \(hours % 24)시간 뒤" : "약 \(max(1, hours))시간 뒤"
            }
            throw QuotaError(wait: wait)
        }
        guard result.status == 0, !result.output.trimmed.isEmpty else { throw AppError("안티그래비티의 로그인이나 사용 한도를 확인해 주세요") }
        return result.output
    }
}
