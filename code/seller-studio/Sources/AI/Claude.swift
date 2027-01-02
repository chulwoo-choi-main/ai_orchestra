import AppKit

extension Assistant {
    // MARK: 클로드

    /// 터미널용 클로드 코드를 먼저 찾고, 없으면 클로드 앱에 들어 있는 것을 쓴다.
    static var claudeProgram: URL? {
        if let own = Tool.find(Settings.claudePaths) { return own }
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
                    "--model", Settings.claudeModel, "--effort", effort, "--json-schema", schema, "--tools", search ? "WebSearch" : "",
                    // 코드 작업용 기본 지시를 빼서 질문마다 드는 토큰을 줄인다.
                    "--system-prompt", "정해진 형식으로 바로 답한다."]
        if search { args += ["--allowedTools", "WebSearch"] }
        let result = try await Tool.run(exe, args, in: dir, input: input, timeout: Settings.answerTimeout, name: "클로드")
        // 한 줄에 하나씩 오는 기록 가운데 마지막 결과를 읽는다.
        let last = result.output.split(separator: "\n").reversed().lazy
            .compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }.first { $0["type"] as? String == "result" }
        if let value = last?["structured_output"], JSONSerialization.isValidJSONObject(value) { return try JSONSerialization.data(withJSONObject: value) }
        CommandLog.note("[클로드의 답] \(last?["subtype"] ?? "없음") \((last?["result"] as? String ?? "").prefix(300)) \(result.errors.suffix(300)) \(result.output.suffix(last == nil ? 600 : 0))")
        throw explain((last?["result"] as? String ?? "") + "\n" + result.errors, .claude)
    }

    static func openLogin() { Assistant.claude.openLogin() }

    var program: URL? { switch self { case .codex: Tool.find(Settings.codexPaths); case .claude: Self.claudeProgram; case .gemini: Tool.find(Settings.antigravityPaths) } }

    /// 터미널을 열어 로그인을 시작한다. 로그인은 판매자가 브라우저에서 직접 한다.
    func openLogin() {
        guard let exe = program else { return }
        let words = switch self { case .codex, .gemini: "login"; case .claude: "auth login --claudeai" }
        let folder = AppFolder.root, file = folder.appendingPathComponent("\(self)-login.command")
        let path = exe.path.replacingOccurrences(of: "'", with: "'\\''")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? "#!/bin/zsh\n'\(path)' \(words) && echo '로그인했어요. 이 창을 닫고 셀러 스튜디오로 돌아가 주세요.'\n".write(to: file, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        NSWorkspace.shared.open(file)
    }
}
