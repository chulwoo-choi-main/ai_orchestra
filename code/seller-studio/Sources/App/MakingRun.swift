import Foundation

enum Phase: Equatable {
    case idle
    case working(String, Double?)
    case done
    /// 실패한 까닭. `canLogin`이면 클로드에 로그인해 이어 갈 수 있다.
    case failed(String, canLogin: Bool)

    var isWorking: Bool { if case .working = self { true } else { false } }
}

/// 만들기 한 번의 상태, 걸린 시간, 단계별 기록. 탭마다 하나씩 있다.
@MainActor
struct MakingRun {
    private(set) var phase = Phase.idle
    private(set) var start = Date()
    /// 만드는 동안 단계마다 적는 기록.
    private(set) var log = WorkLog()
    /// 지금 보이는 결과를 만드는 데 걸린 시간(초)과, 그때의 단계별 기록.
    private(set) var took: TimeInterval?
    private(set) var steps: [WorkLog.Step] = []
    fileprivate var task: Task<Void, Never>?

    fileprivate mutating func begin() { (start, log, phase) = (Date(), WorkLog(), .working("준비하고 있어요", nil)) }
    fileprivate mutating func finish() { (took, steps, phase) = (Date().timeIntervalSince(start), log.steps, .done) }
    fileprivate mutating func stop(_ phase: Phase) { self.phase = phase }
    /// 끝난 뒤에 늦게 온 안내는 보여 주지 않는다.
    mutating func show(_ text: String, _ value: Double? = nil) { if phase.isWorking { phase = .working(text, value) } }
    func cancel() { task?.cancel() }
}

extension AppModel {
    typealias Step = @MainActor (String) -> Void

    /// 만들기를 시작한다. 진행 안내, 걸린 시간, 멈춤과 실패를 한곳에서 맡고, 단계는 모두 그 만들기의 기록에 적는다.
    func start(_ run: ReferenceWritableKeyPath<AppModel, MakingRun>, hasResult: @escaping @MainActor () -> Bool, _ work: @escaping @MainActor (@escaping Step) async throws -> Void) {
        self[keyPath: run].begin()
        self[keyPath: run].task = WorkLog.$current.withValue(self[keyPath: run].log) {
            Task {
                // 만드는 동안 맥이 잠들지 않게 한다.
                let awake = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "만들기")
                defer { ProcessInfo.processInfo.endActivity(awake) }
                do {
                    try await work { self[keyPath: run].show($0) }
                    self[keyPath: run].finish()
                } catch {
                    self[keyPath: run].stop(error is CancellationError || Task.isCancelled ? (hasResult() ? .done : .idle)
                        : .failed(error.localizedDescription, canLogin: (error as? Assistant.Exhausted)?.canLogin ?? false))
                }
            }
        }
    }
}
