import Combine
import Foundation

/// 화면에 보여 줄 남은 사용량. 읽는 데 몇 초 걸려서 세 프로그램에 함께 묻는다.
@MainActor
final class UsageBoard: ObservableObject {
    @Published private(set) var states: [Assistant: AIUsage.State] = [:]
    /// 이 맥의 AI가 오늘 만든 수.
    @Published private(set) var local: [LocalAI: String] = [:]
    @Published private(set) var checked: Date?
    @Published private(set) var isReading = false

    private var watch: Task<Void, Never>?
    private var counting: AnyCancellable?
    /// 읽는 중에 들어온 새로고침. 버리지 않고 끝난 뒤에 한 번 더 읽는다.
    private var again = false

    /// 앱이 켜져 있는 동안 이어서 확인한다. 화면에 맡기면 화면이 새로 그려질 때 확인이 취소되므로 여기서 한 번만 시작한다.
    func start() {
        guard watch == nil else { return }
        // 하나 만들 때마다, 그리고 밤 12시에 오늘 만든 수를 바로 고친다.
        let center = NotificationCenter.default
        counting = center.publisher(for: LocalAI.changed).merge(with: center.publisher(for: .NSCalendarDayChanged))
            .receive(on: DispatchQueue.main).sink { [weak self] _ in MainActor.assumeIsolated { self?.count() } }
        watch = Task {
            while !Task.isCancelled {
                await refresh()
                try? await Task.sleep(for: .seconds(Settings.usageRefresh))
            }
        }
    }

    func refresh() async {
        count()
        guard !isReading else { again = true; return }
        isReading = true
        defer { isReading = false }
        repeat {
            again = false
            await withTaskGroup(of: (Assistant, AIUsage.State).self) { group in
                for ai in Assistant.allCases { group.addTask { (ai, await AIUsage.read(ai)) } }
                for await (ai, state) in group { states[ai] = state }
            }
            checked = Date()
        } while again
    }

    private func count() { local = Dictionary(uniqueKeysWithValues: LocalAI.allCases.map { ($0, $0.today) }) }
}
