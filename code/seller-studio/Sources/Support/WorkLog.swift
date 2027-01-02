import Foundation

/// 만드는 동안 단계마다 시작하고 끝난 때를 적는다. 함께 도는 단계도 따로 적히고, 실제로 한 단계만 남는다.
@MainActor
final class WorkLog: ObservableObject {
    struct Step: Identifiable {
        enum State { case working, done, stopped }
        let id: Int, name: String, start: Date
        var end: Date?, state = State.working
    }

    @Published private(set) var steps: [Step] = []

    /// 지금 만드는 일의 기록. 이 안에서 시작한 일은 모두 같은 기록에 적힌다. 없으면 적지 않는다.
    @TaskLocal nonisolated static var current: WorkLog?

    /// 단계 하나를 하고 끝난 때를 적는다. 오류가 나면 마치지 못한 단계로 적는다.
    nonisolated static func step<T>(_ name: String, _ work: () async throws -> T) async rethrows -> T {
        guard let log = current else { return try await work() }
        let id = await log.begin(name)
        do {
            let value = try await work()
            await log.end(id, .done)
            return value
        } catch {
            await log.end(id, .stopped)
            throw error
        }
    }

    private func begin(_ name: String) -> Int {
        steps.append(Step(id: steps.count, name: name, start: Date()))
        return steps.count - 1
    }

    private func end(_ id: Int, _ state: Step.State) {
        steps[id].end = Date()
        steps[id].state = state
    }
}
