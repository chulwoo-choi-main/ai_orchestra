import SwiftUI

/// 처음 켰을 때 빠진 것을 설치하고, AI에 로그인하게 돕는 창.
struct SetupView: View {
    @ObservedObject var installer: Installer
    @ObservedObject var board: UsageBoard

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(installer.isComplete ? "설치를 마쳤어요" : "필요한 것을 설치해요").font(.title2.bold())
                Text(installer.isComplete ? "이제 모든 기능을 쓸 수 있어요. AI에 로그인하지 않았다면 아래에서 한 곳만 로그인해 주세요." : "처음 한 번만 해요. 인터넷에서 약 \(Self.giga(total))를 받아서 오래 걸릴 수 있어요. 중간에 꺼도 다음에 이어서 받아요.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if !installer.isComplete {
                HStack(spacing: 10) {
                    ProgressView(value: installer.progress)
                    Text("\(Int(installer.progress * 100))%").monospacedDigit().bold().frame(width: 44, alignment: .trailing)
                }
                .accessibilityElement(children: .combine)
            }
            if let problem = installer.problem { Text(problem).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            VStack(spacing: 0) {
                ForEach(installer.items) { item in
                    if item != installer.items.first { Divider() }
                    row(item)
                }
            }
            if !SetupItem.video.fits {
                Text("이 맥은 메모리가 16GB보다 작아서 말하듯 읽는 음성 모델, 이미지 모델, 동영상 모델은 설치하지 않아요. 나머지 기능은 그대로 쓸 수 있어요.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Text("AI는 클로드, 코덱스, 안티그래비티 중 한 곳만 로그인해도 돼요. 로그인은 브라우저에서 직접 해 주세요.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                if installer.isRunning { Button("멈추기", action: installer.pause) }
                Spacer()
                if !installer.isRunning, !installer.isComplete { Button(isRetry ? "다시 시도" : "설치 시작", action: installer.start) }
                Button(installer.isComplete ? "시작하기" : installer.isRunning ? "설치하면서 앱 쓰기" : "닫기") { installer.isShown = false }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }
        .padding(24).frame(width: 560)
        // 브라우저에서 로그인하고 돌아오면 바로 확인한다.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in Task { await board.refresh() } }
    }

    private var total: Int64 { installer.items.filter { installer.states[$0] != .done }.reduce(0) { $0 + $1.size } }
    private var isRetry: Bool { installer.problem != nil || installer.states.values.contains { if case .failed = $0 { true } else { false } } }
    private static func giga(_ bytes: Int64) -> String { bytes < 1_000_000_000 ? "\(bytes / 1_000_000)MB" : String(format: "%.0fGB", Double(bytes) / 1_000_000_000) }

    private func row(_ item: SetupItem) -> some View {
        let state = installer.states[item] ?? .waiting
        return HStack(spacing: 10) {
            icon(state).frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                if case .failed(let reason) = state { Text(reason).font(.caption).foregroundStyle(.red).lineLimit(3) } else { Text(item.use).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 8)
            if state == .done, let ai = item.assistant { login(ai) } else { Text(status(state, item)).font(.callout).monospacedDigit().foregroundStyle(.secondary) }
        }
        .padding(.vertical, 7)
    }

    private func status(_ state: Installer.State, _ item: SetupItem) -> String {
        switch state {
        case .waiting: Self.giga(item.size)
        case .working(let value): value.map { "\(Int($0 * 100))%" } ?? "설치하는 중"
        case .done: "설치됨"
        case .failed: "실패"
        }
    }

    @ViewBuilder private func icon(_ state: Installer.State) -> some View {
        switch state {
        case .waiting: Image(systemName: "circle").foregroundStyle(.tertiary)
        case .working: ProgressView().controlSize(.small)
        case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .failed: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
        }
    }

    @ViewBuilder private func login(_ ai: Assistant) -> some View {
        switch board.states[ai] {
        case .limits: Text("로그인됨").font(.callout).foregroundStyle(.secondary)
        case .problem("로그인 필요"), .problem("확인 안 됨"), .problem("설치 안 됨"): Button("로그인") { ai.openLogin() }
        case .problem(let text): Text(text).font(.callout).foregroundStyle(.secondary)
        case nil: Text("확인하는 중").font(.callout).foregroundStyle(.secondary)
        }
    }
}
