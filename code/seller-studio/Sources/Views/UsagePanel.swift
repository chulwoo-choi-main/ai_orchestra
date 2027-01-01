import SwiftUI

/// 왼쪽 아래에 늘 보이는 AI별 사용량. 한도가 있는 AI는 남은 양을, 이 맥의 AI는 오늘 만든 수를 보여 준다.
struct UsagePanel: View {
    @ObservedObject var board: UsageBoard
    let isBusy: Bool
    @ObservedObject private var installer = Installer.shared

    private struct Row: Identifiable { let id: String, name: String, limit: AIUsage.Limit?, problem: String }
    private var rows: [Row] {
        Assistant.allCases.flatMap { ai -> [Row] in
            switch board.states[ai] {
            case .limits(let limits): limits.enumerated().map { Row(id: "\(ai.rawValue)\($0.offset)", name: $0.offset == 0 ? ai.rawValue : "", limit: $0.element, problem: "") }
            case .problem(let text): [Row(id: ai.rawValue, name: ai.rawValue, limit: nil, problem: text)]
            case nil: [Row(id: ai.rawValue, name: ai.rawValue, limit: nil, problem: "확인하는 중")]
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("AI 토큰 잔여량").font(.callout.bold())
                Spacer(minLength: 4)
                // 값이 그대로여도 다시 확인한 것을 알 수 있게 초까지 보여 준다.
                Text(board.isReading ? "확인하는 중" : board.checked.map { "\(Self.exact($0)) 확인" } ?? "").font(.caption).monospacedDigit().foregroundStyle(.secondary)
                Button { Task { await board.refresh() } } label: {
                    Group { if board.isReading { ProgressView().controlSize(.small) } else { Image(systemName: "arrow.clockwise") } }
                        .frame(width: 28, height: 24).contentShape(Rectangle())
                }
                    .buttonStyle(.borderless).disabled(board.isReading).help("지금 다시 확인해요. 확인하는 데는 사용량이 들지 않아요.").accessibilityLabel("남은 사용량 다시 확인")
            }
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 5) {
                ForEach(rows) { row in
                    GridRow {
                        Text(row.name).fixedSize()
                        if let limit = row.limit {
                            Text(limit.span).foregroundStyle(.secondary)
                            ProgressView(value: Double(limit.left), total: 100).tint(limit.left <= 10 ? .red : limit.left <= 30 ? .orange : .green).accessibilityHidden(true)
                            Text(limit.left == 0 ? "다 씀" : "\(limit.left)%").bold().gridColumnAlignment(.trailing)
                            Text(limit.reset.map(Self.short) ?? "").foregroundStyle(.secondary).gridColumnAlignment(.trailing)
                        } else {
                            Text(row.problem).foregroundStyle(.secondary).gridCellColumns(4)
                        }
                    }
                    .lineLimit(1)
                    .help(row.limit.map { "\($0.span) 한도가 \($0.left)% 남았어요." + ($0.reset.map { " \(Self.full($0))에 다시 채워져요." } ?? "") } ?? row.problem)
                    .accessibilityElement(children: .combine)
                }
            }
            .font(.caption).monospacedDigit()
            Text("막대는 남은 양, 오른쪽은 다시 채워지는 때예요.").font(.caption2).foregroundStyle(.secondary)
            Divider()
            Text("이 맥에서 만드는 AI (사용 제한 없음)").font(.caption).foregroundStyle(.secondary)
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 5) {
                ForEach(LocalAI.allCases, id: \.self) { ai in
                    GridRow {
                        Text(ai.name)
                        Text(ai.model).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                        Text(board.local[ai] ?? "").bold().gridColumnAlignment(.trailing)
                    }
                    .lineLimit(1)
                    .help(ai.isInstalled ? "이 맥 안에서 만들어서 사용량이 줄지 않아요. 밤 12시에 0부터 다시 세요." : "이 AI가 설치되어 있지 않아요.")
                    .accessibilityElement(children: .combine)
                }
            }
            .font(.caption).monospacedDigit()
            if !installer.isComplete {
                Button(installer.isRunning ? "설치하는 중 \(Int(installer.progress * 100))%" : "필요한 것 설치") { installer.isShown = true }.controlSize(.small).monospacedDigit()
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .onAppear { board.start() }
        // 만들기가 끝나면 줄어든 양을 바로 보여 준다.
        .onChange(of: isBusy) { _, busy in if !busy { Task { await board.refresh() } } }
    }

    private static let korean = Locale(identifier: "ko_KR")
    private static func time(_ date: Date) -> String { date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: korean)) }
    private static func exact(_ date: Date) -> String { date.formatted(Date.FormatStyle(date: .omitted, time: .standard, locale: korean)) }
    private static func day(_ date: Date) -> String { date.formatted(Date.FormatStyle(locale: korean).month(.wide).day()) }
    private static func short(_ date: Date) -> String { Calendar.current.isDateInToday(date) ? time(date) : day(date) }
    static func full(_ date: Date) -> String { "\(day(date)) \(time(date))" }
}
