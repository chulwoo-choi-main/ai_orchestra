import Foundation

/// 코덱스와 안티그래비티 같은 명령줄 프로그램을 실행한다.
enum Tool {
    struct Result { let status: Int32; let output: String; let errors: String; var log: String { output + "\n" + errors } }

    static func find(_ paths: [String]) -> URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return paths.map { $0.replacingOccurrences(of: "~", with: home) }
            .first { FileManager.default.isExecutableFile(atPath: $0) }.map { URL(fileURLWithPath: $0) }
    }

    /// 작업용 임시 폴더를 만들어 쓰고 지운다.
    static func withFolder<T>(_ body: (URL) async throws -> T) async throws -> T {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("seller-studio-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        return try await body(dir)
    }

    private static var environment: [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "\(NSHomeDirectory())/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        // 다른 클로드 작업에서 이 앱을 실행해도 그 작업의 로그인 정보를 쓰지 않는다.
        for key in env.keys where key.hasPrefix("CLAUDE") || key.hasPrefix("ANTHROPIC") { env[key] = nil }
        env.merge(Settings.engineEnvironment) { $1 }
        return env
    }

    /// 한 줄씩 묻고 답하는 프로그램에 말을 보내고, `wanted`에 맞는 답 한 줄이 오면 끝낸다. 입력을 닫으면 답하기 전에 끝나는 프로그램(코덱스)에 쓴다.
    static func converse(_ exe: URL, _ args: [String], in dir: URL, lines: [String], timeout: TimeInterval, name: String, wanted: (String) -> Bool) async throws -> String {
        let out = dir.appendingPathComponent(".talk.txt"), process = Process(), input = Pipe()
        FileManager.default.createFile(atPath: out.path, contents: nil)
        (process.executableURL, process.arguments, process.currentDirectoryURL, process.environment) = (exe, args, dir, environment)
        (process.standardInput, process.standardOutput, process.standardError) = (input, try FileHandle(forWritingTo: out), FileHandle.nullDevice)
        // 프로그램이 먼저 끝나도 앱까지 꺼지지 않게 한다.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        try process.run()
        defer { if process.isRunning { process.terminate() } }
        try input.fileHandleForWriting.write(contentsOf: Data((lines.joined(separator: "\n") + "\n").utf8))
        let start = Date()
        while Date().timeIntervalSince(start) < timeout {
            try Task.checkCancellation()
            let running = process.isRunning
            // 마지막 줄은 아직 쓰는 중일 수 있다.
            let said = ((try? String(contentsOf: out, encoding: .utf8)) ?? "").components(separatedBy: "\n").dropLast()
            if let answer = said.first(where: wanted) { return answer }
            if !running { throw AppError("\(name)가 답하지 않고 끝났어요.") }
            try? await Task.sleep(for: .milliseconds(100))
        }
        throw AppError("\(name)의 답이 너무 늦어요. 잠시 뒤 다시 시도해 주세요.")
    }

    static func run(_ exe: URL, _ args: [String], in dir: URL, input: String = "", timeout: TimeInterval, name: String) async throws -> Result {
        // 입출력은 파일로 주고받는다. 파이프가 가득 차서 멈추는 일을 막는다.
        let files = ["in", "out", "err"].map { dir.appendingPathComponent(".\($0).txt") }
        try input.write(to: files[0], atomically: true, encoding: .utf8)
        for file in files[1...] { FileManager.default.createFile(atPath: file.path, contents: nil) }
        let process = Process()
        process.executableURL = exe
        process.arguments = args
        process.currentDirectoryURL = dir
        process.environment = environment
        process.standardInput = try FileHandle(forReadingFrom: files[0])
        process.standardOutput = try FileHandle(forWritingTo: files[1])
        process.standardError = try FileHandle(forWritingTo: files[2])
        try process.run()
        let start = Date()
        while process.isRunning {
            if Task.isCancelled { process.terminate(); throw CancellationError() }
            if Date().timeIntervalSince(start) > timeout {
                process.terminate()
                throw AppError("\(name)의 답이 너무 늦어요. 잠시 뒤 다시 시도해 주세요.")
            }
            try? await Task.sleep(for: .milliseconds(150))
        }
        func read(_ url: URL) -> String { (try? String(contentsOf: url, encoding: .utf8)) ?? "" }
        return Result(status: process.terminationStatus, output: read(files[1]), errors: read(files[2]))
    }
}

/// AI에게 받을 답의 형식(JSON Schema).
enum Schema {
    static let string = "{\"type\":\"string\"}"
    static let integer = "{\"type\":\"integer\"}"
    static let number = "{\"type\":\"number\"}"
    static let bool = "{\"type\":\"boolean\"}"
    static let strings = array(string)
    static func array(_ item: String) -> String { "{\"type\":\"array\",\"items\":\(item)}" }
    static func oneOf(_ values: [String]) -> String { "{\"type\":\"string\",\"enum\":[\(values.map { "\"\($0)\"" }.joined(separator: ","))]}" }
    static func object(_ fields: [(String, String)]) -> String {
        let props = fields.map { "\"\($0.0)\":\($0.1)" }.joined(separator: ",")
        let names = fields.map { "\"\($0.0)\"" }.joined(separator: ",")
        return "{\"type\":\"object\",\"additionalProperties\":false,\"required\":[\(names)],\"properties\":{\(props)}}"
    }
}
