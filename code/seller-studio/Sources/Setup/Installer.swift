import Foundation

/// 빠진 것을 하나씩 내려받아 설치한다. 멈추거나 앱을 꺼도 받은 것은 남아 있어 다음에 이어서 받는다.
@MainActor
final class Installer: ObservableObject {
    static let shared = Installer()

    enum State: Equatable { case waiting, working(Double?), done, failed(String) }

    @Published private(set) var states: [SetupItem: State] = [:]
    @Published private(set) var isRunning = false
    @Published private(set) var problem: String?
    @Published var isShown = false
    private var task: Task<Void, Never>?
    private var process: Process?

    /// 설치 창에 보여 줄 것. 이미 있는 것도 함께 보여 준다.
    let items = SetupItem.allCases.filter(\.fits)
    var isComplete: Bool { items.allSatisfy { states[$0] == .done } }
    /// 전체 진행률. 크기가 큰 모델이 대부분을 차지한다.
    var progress: Double {
        let total = items.reduce(0.0) { $0 + Double($1.size) }
        return items.reduce(0.0) { sum, item in
            let part: Double = switch states[item] { case .done: 1; case .working(let value): value ?? 0; default: 0 }
            return sum + part * Double(item.size)
        } / total
    }

    /// 앱을 켤 때 빠진 것이 있으면 창을 열고 바로 설치한다. 판매자가 멈춘 적이 있으면 혼자 시작하지 않는다.
    func open() {
        refresh()
        guard !isComplete, !UserDefaults.standard.bool(forKey: "setupStopped") else { return }
        isShown = true
        start()
    }

    func refresh() {
        for item in items where !isRunning { states[item] = item.isInstalled ? .done : .waiting }
    }

    func start() {
        guard !isRunning else { return }
        UserDefaults.standard.removeObject(forKey: "setupStopped")
        refresh()
        task = Task { await install(items.filter { states[$0] != .done }) }
    }

    func pause() {
        UserDefaults.standard.set(true, forKey: "setupStopped")
        stop()
    }

    /// 내려받는 프로그램까지 함께 멈춘다.
    func stop() {
        task?.cancel()
        if let process, process.isRunning { Self.end(process) }
    }

    func install(_ wanted: [SetupItem]) async {
        (isRunning, problem) = (true, nil)
        // 내려받는 동안 맥이 잠들지 않게 한다.
        let awake = ProcessInfo.processInfo.beginActivity(options: .idleSystemSleepDisabled, reason: "필요한 것 설치")
        defer {
            ProcessInfo.processInfo.endActivity(awake)
            (isRunning, process) = (false, nil)
            refreshUnfinished()
            if isComplete { AppModel.shared.useNewEngines() }
        }
        if let short = Self.shortage(wanted) { problem = short; return }
        for item in wanted {
            if Task.isCancelled { return }
            states[item] = .working(item.folder == nil ? nil : 0)
            do {
                try await run(item)
                guard item.isInstalled else { throw AppError("설치했지만 실행할 수 없어요.") }
                states[item] = .done
                if item.assistant != nil { Task { await AppModel.shared.usage.refresh() } } else { NotificationCenter.default.post(name: LocalAI.changed, object: nil) }
            } catch is CancellationError { return } catch { states[item] = .failed(error.localizedDescription) }
        }
    }

    /// 멈춘 것은 기다리는 것으로 되돌린다. 실패한 까닭은 남긴다.
    private func refreshUnfinished() {
        for item in items { if case .working = states[item] { states[item] = .waiting } }
    }

    private func run(_ item: SetupItem) async throws {
        let (file, args) = item.script
        guard let script = Bundle.main.url(forResource: file, withExtension: "sh") else { throw AppError("앱 안에 설치 도구가 없어요.") }
        let log = Self.log(item)
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let output = try FileHandle(forWritingTo: log), process = Process()
        defer { try? output.close() }
        (process.executableURL, process.arguments) = (URL(fileURLWithPath: "/bin/bash"), [script.path] + args)
        process.environment = Tool.environment.merging(["HOME": NSHomeDirectory(), "HF_HUB_DISABLE_TELEMETRY": "1"]) { $1 }
        (process.standardInput, process.standardOutput, process.standardError) = (FileHandle.nullDevice, output, output)
        try process.run()
        self.process = process
        while process.isRunning {
            if Task.isCancelled { Self.end(process); throw CancellationError() }
            try? await Task.sleep(for: .seconds(1))
            if let folder = item.folder {
                let size = await Task.detached { Self.size(folder) }.value
                if process.isRunning { states[item] = .working(min(0.99, Double(size) / Double(item.size))) }
            }
        }
        try Task.checkCancellation()
        guard process.terminationStatus == 0 else { throw AppError(Self.reason(log)) }
    }

    // MARK: 도구

    nonisolated static func log(_ item: SetupItem) -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("seller-studio-setup-\(item.rawValue).txt") }

    private static func reason(_ log: URL) -> String {
        let text = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        if ["Could not resolve host", "Failed to connect", "Network is unreachable", "timed out", "dns error", "ConnectError", "ConnectionError", "error sending request"].contains(where: { text.localizedCaseInsensitiveContains($0) }) {
            return "인터넷 연결이 끊겼어요. 연결을 확인하고 [다시 시도]를 눌러 주세요. 이어서 받아요."
        }
        if text.localizedCaseInsensitiveContains("No space left") { return "저장 공간이 모자라요. 공간을 비우고 [다시 시도]를 눌러 주세요." }
        return "설치하지 못했어요. " + (text.split(whereSeparator: \.isNewline).last.map { String($0.suffix(160)) } ?? "")
    }

    /// 이미 받은 만큼은 빼고 센다. 내려받는 동안 잠깐 더 쓰는 공간까지 넉넉히 둔다.
    private static func shortage(_ items: [SetupItem]) -> String? {
        let need = items.reduce(Int64(0)) { $0 + max(0, $1.size - ($1.folder.map(size) ?? 0)) } + 5_000_000_000
        let home = URL(fileURLWithPath: NSHomeDirectory())
        guard let free = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage, free < need else { return nil }
        return "저장 공간이 모자라요. \(need / 1_000_000_000)GB가 필요한데 \(free / 1_000_000_000)GB만 남았어요. 공간을 비우고 [다시 시도]를 눌러 주세요."
    }

    nonisolated private static func size(_ folder: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey]
        guard let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: Array(keys)) else { return 0 }
        return files.reduce(into: Int64(0)) { $0 += Int64((try? ($1 as? URL)?.resourceValues(forKeys: keys))?.totalFileAllocatedSize ?? 0) }
    }

    /// 설치 스크립트가 부른 프로그램(curl, 파이썬)까지 한 묶음으로 끝낸다.
    private static func end(_ process: Process) {
        let pid = process.processIdentifier
        if getpgid(pid) == pid { kill(-pid, SIGTERM) } else { process.terminate() }
    }
}
