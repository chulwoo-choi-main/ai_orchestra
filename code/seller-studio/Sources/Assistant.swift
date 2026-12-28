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
        func block(_ ai: Assistant) { lock.withLock { full[ai] = Date() + 600 } }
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

    static func ask<T: Decodable>(_ prompt: String, schema: String, photos: [CGImage], effort: String) async throws -> T {
        var failures: [(Assistant, Failure)] = []
        for ai in memory.ready {
            try Task.checkCancellation()
            do {
                let data = try await ai.answer(prompt, schema: schema, photos: photos, effort: effort)
                guard let value = try? JSONDecoder().decode(T.self, from: data) else { throw Failure(kind: .other, text: "\(ai.rawValue)의 답을 읽지 못했어요. 다시 시도해 주세요.") }
                memory.latest = ai
                if CommandLine.arguments.contains("--cli"), ai != .codex { print("[\(ai.rawValue)가 답함]") }
                return value
            } catch is CancellationError { throw CancellationError() } catch {
                let failure = error as? Failure ?? Failure(kind: .other, text: error.localizedDescription)
                if failure.kind == .quota { memory.block(ai) }
                // 인터넷이 끊겼으면 다른 AI도 쓸 수 없다.
                if failure.kind == .offline { throw failure }
                if CommandLine.arguments.contains("--cli") { print("[\(ai.rawValue) 실패] \(failure.text)") }
                failures.append((ai, failure))
            }
        }
        throw Exhausted(failures: failures)
    }

    private func answer(_ prompt: String, schema: String, photos: [CGImage], effort: String) async throws -> Data {
        let pictures = photos.compactMap { $0.fitted(maxSide: 1024)?.jpeg(quality: 0.85) }
        return try await Tool.withFolder { dir in
            switch self {
            case .codex: try await Self.codex(prompt, schema, pictures, effort, dir)
            case .claude: try await Self.claude(prompt, schema: schema, pictures: pictures, effort: effort, in: dir)
            case .gemini: try await Self.gemini(prompt, schema, pictures, effort, dir)
            }
        }
    }

    private static func save(_ pictures: [Data], in dir: URL) throws -> [String] {
        try pictures.enumerated().map { i, data in
            let url = dir.appendingPathComponent("photo\(i + 1).jpg")
            try data.write(to: url)
            return url.path
        }
    }

    // MARK: 코덱스

    private static func codex(_ prompt: String, _ schema: String, _ pictures: [Data], _ effort: String, _ dir: URL) async throws -> Data {
        guard let exe = Tool.find(["~/.local/bin/codex", "/opt/homebrew/bin/codex", "/usr/local/bin/codex", "/Applications/ChatGPT.app/Contents/Resources/codex"]) else {
            throw Failure(kind: .missing, text: "코덱스가 설치되어 있지 않아요.")
        }
        let images = try save(pictures, in: dir).flatMap { ["-i", $0] }
        let schemaFile = dir.appendingPathComponent("schema.json"), answer = dir.appendingPathComponent("answer.json")
        try schema.write(to: schemaFile, atomically: true, encoding: .utf8)
        for model in CopyWriter.models {
            try? FileManager.default.removeItem(at: answer)
            var args = ["exec"] + images
            if let model { args += ["-m", model] }
            args += ["-c", "model_reasoning_effort=\(effort)", "--ephemeral", "--skip-git-repo-check", "--sandbox", "read-only",
                     "--output-schema", schemaFile.path, "-C", dir.path, "-o", answer.path, "-"]
            let result = try await Tool.run(exe, args, in: dir, input: prompt, timeout: CopyWriter.timeout, name: "코덱스")
            if result.status == 0, let data = try? Data(contentsOf: answer) { return data }
            if result.log.contains("model_not_found") || result.log.contains("is not supported when using Codex") { continue }
            throw explain(result.log, .codex)
        }
        throw Failure(kind: .other, text: "이 계정에서 쓸 수 있는 코덱스 모델을 찾지 못했어요. 코덱스를 업데이트해 주세요.")
    }

    // MARK: 클로드

    /// 터미널용 클로드 코드를 먼저 찾고, 없으면 클로드 앱에 들어 있는 것을 쓴다.
    static var claudeProgram: URL? {
        if let own = Tool.find(["~/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude"]) { return own }
        let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Claude/claude-code"), files = FileManager.default
        func inside(_ url: URL) -> [URL] { (try? files.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? [] }
        let versions = inside(root).sorted { $0.lastPathComponent.compare($1.lastPathComponent, options: .numeric) == .orderedDescending }
        return versions.flatMap { [$0] + inside($0) }.map { $0.appendingPathComponent("claude.app/Contents/MacOS/claude") }.first { files.isExecutableFile(atPath: $0.path) }
    }

    /// 사진과 질문을 함께 보낸다. `search`일 때만 웹 검색을 쓸 수 있고, 파일이나 명령은 언제나 쓸 수 없다.
    static func claude(_ prompt: String, schema: String, pictures: [Data], effort: String, search: Bool = false, in dir: URL) async throws -> Data {
        guard let exe = claudeProgram else { throw Failure(kind: .missing, text: "클로드가 설치되어 있지 않아요.") }
        let images: [[String: Any]] = pictures.map { ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": $0.base64EncodedString()]] }
        let message: [String: Any] = ["type": "user", "message": ["role": "user", "content": images + [["type": "text", "text": prompt]]]]
        let input = String(decoding: try JSONSerialization.data(withJSONObject: message), as: UTF8.self) + "\n"
        var args = ["-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose", "--safe-mode", "--strict-mcp-config", "--no-session-persistence",
                    "--model", "sonnet", "--effort", effort, "--json-schema", schema, "--tools", search ? "WebSearch" : ""]
        if search { args += ["--allowedTools", "WebSearch"] }
        let result = try await Tool.run(exe, args, in: dir, input: input, timeout: CopyWriter.timeout, name: "클로드")
        // 한 줄에 하나씩 오는 기록 가운데 마지막 결과를 읽는다.
        let last = result.output.split(separator: "\n").reversed().lazy
            .compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }.first { $0["type"] as? String == "result" }
        if let value = last?["structured_output"], JSONSerialization.isValidJSONObject(value) { return try JSONSerialization.data(withJSONObject: value) }
        throw explain((last?["result"] as? String ?? "") + "\n" + result.errors, .claude)
    }

    /// 터미널을 열어 클로드 로그인을 시작한다. 로그인은 판매자가 브라우저에서 직접 한다.
    static func openLogin() {
        guard let exe = claudeProgram else { return }
        let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/SellerStudio"), file = folder.appendingPathComponent("claude-login.command")
        let path = exe.path.replacingOccurrences(of: "'", with: "'\\''")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? "#!/bin/zsh\n'\(path)' auth login --claudeai && echo '로그인했어요. 셀러 스튜디오로 돌아가 [다시 시도]를 눌러 주세요.'\n".write(to: file, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        NSWorkspace.shared.open(file)
    }

    // MARK: 안티그래비티

    private static func gemini(_ prompt: String, _ schema: String, _ pictures: [Data], _ effort: String, _ dir: URL) async throws -> Data {
        let paths = try save(pictures, in: dir), file = dir.appendingPathComponent("schema.json")
        try schema.write(to: file, atomically: true, encoding: .utf8)
        let first = paths.isEmpty ? "" : "먼저 다음 이미지 파일을 순서대로 열어 보세요. 아래에서 말하는 첨부 이미지입니다. 다른 파일은 읽지 마세요.\n\(paths.joined(separator: "\n"))\n\n"
        do {
            let output = try await Studio.gemini(["--effort", effort, "--json-schema", file.path, "-p", first + prompt], in: dir, timeout: CopyWriter.timeout)
            guard let root = try? JSONSerialization.jsonObject(with: Data(output.utf8)) as? [String: Any], let value = root["structured_output"], JSONSerialization.isValidJSONObject(value) else {
                throw Failure(kind: .other, text: "안티그래비티의 답을 읽지 못했어요.")
            }
            return try JSONSerialization.data(withJSONObject: value)
        } catch let error as QuotaError { throw Failure(kind: .quota, text: error.localizedDescription) }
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
