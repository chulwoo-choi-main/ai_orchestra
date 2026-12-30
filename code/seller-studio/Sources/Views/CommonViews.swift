import SwiftUI

// MARK: - 공통

/// "4분 5초"처럼 읽기 쉽게 쓴 시간.
func clock(_ seconds: TimeInterval) -> String {
    let s = max(0, Int(seconds))
    return s < 60 ? "\(s)초" : "\(s / 60)분 \(s % 60)초"
}

/// 완성한 뒤 결과 맨 위에 걸린 시간을 크게 보여 준다.
struct TookText: View {
    let name: String
    let seconds: TimeInterval?
    var body: some View {
        if let seconds {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text("\(name) 완성").font(.headline)
                Spacer(minLength: 8)
                Text("걸린 시간 \(clock(max(1, seconds)))").font(.headline).monospacedDigit()
            }
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.green.opacity(0.14)))
            .accessibilityElement(children: .combine)
        }
    }
}

/// "오후 11:45:10"처럼 쓴 시각.
func clockTime(_ date: Date) -> String { date.formatted(Date.FormatStyle(date: .omitted, time: .standard, locale: Locale(identifier: "ko_KR"))) }

/// 단계마다 완료한 시각과 걸린 시간.
struct StepList: View {
    let steps: [WorkLog.Step]
    /// 제목에 "완료 시각"이라고 적힌 좁은 자리에서는 시각만 쓴다.
    var short = false
    var body: some View {
        if !steps.isEmpty {
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                ForEach(steps) { step in
                    GridRow {
                        Group {
                            switch step.state {
                            case .working: Image(systemName: "circle.dotted").foregroundStyle(.secondary)
                            case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            case .stopped: Image(systemName: "xmark.circle").foregroundStyle(.orange)
                            }
                        }
                        .accessibilityHidden(true)
                        Text(step.name).fixedSize(horizontal: false, vertical: true)
                        Text(step.end.map { clockTime($0) + (step.state == .stopped ? " 멈춤" : short ? "" : " 완료") } ?? "하는 중").foregroundStyle(step.end == nil ? .secondary : .primary).fixedSize()
                        Text(step.end.map { clock(max(1, $0.timeIntervalSince(step.start))) } ?? "").foregroundStyle(.secondary).fixedSize().gridColumnAlignment(.trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .font(.callout).monospacedDigit()
        }
    }
}

/// 만드는 동안 단계가 끝날 때마다 바뀌는 목록.
struct LiveSteps: View {
    @ObservedObject var log: WorkLog
    var body: some View { StepList(steps: log.steps) }
}

/// 결과와 함께 보여 주는 단계별 완료 시각.
struct StepSummary: View {
    let steps: [WorkLog.Step]
    var body: some View {
        if !steps.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("단계별 완료 시각").font(.callout.bold())
                StepList(steps: steps, short: true)
                if zip(steps, steps.dropFirst()).contains(where: { $1.start < $0.end ?? .distantFuture }) {
                    Text("함께 하는 단계가 있어서, 더하면 전체 걸린 시간보다 길 수 있어요.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
        }
    }
}

struct StatusArea<Result: View>: View {
    let phase: Phase
    let start: Date
    let log: WorkLog
    let hasPhotos: Bool
    let guide: String
    let retry: () -> Void
    let basic: () -> Void
    let cancel: () -> Void
    @ViewBuilder let result: () -> Result

    var body: some View {
        switch phase {
        case .done: result()
        case .idle: center { Text(hasPhotos ? guide : "왼쪽에 상품 사진을 먼저 추가해 주세요.").foregroundStyle(.secondary) }
        case .working(let text, let value):
            center {
                if let value { ProgressView(value: value).frame(width: 260) } else { ProgressView() }
                Text(value.map { "\(text) (\(Int($0 * 100))%)" } ?? text).monospacedDigit().multilineTextAlignment(.center)
                TimelineView(.periodic(from: start, by: 1)) { now in
                    Label("걸린 시간 \(clock(now.date.timeIntervalSince(start)))", systemImage: "clock").monospacedDigit().foregroundStyle(.secondary)
                }
                LiveSteps(log: log)
                Button("취소", action: cancel)
            }
        case .failed(let reason, let canLogin):
            center {
                Image(systemName: "exclamationmark.triangle").font(.largeTitle).foregroundStyle(.orange)
                Text(reason).multilineTextAlignment(.center).frame(maxWidth: 440).textSelection(.enabled)
                HStack {
                    if canLogin { Button("클로드 로그인", action: Assistant.openLogin).buttonStyle(.borderedProminent) }
                    Button("다시 시도", action: retry)
                    Button("AI 없이 만들기", action: basic)
                }
                .disabled(!hasPhotos)
                LiveSteps(log: log)
            }
        }
    }

    private func center<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(spacing: 14, content: content).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct EditField: View {
    let title: String
    @Binding var text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            TextField(title, text: $text, axis: .vertical).textFieldStyle(.roundedBorder).labelsHidden()
        }
    }
}

struct CheckList: View {
    let items: [String]
    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Label("올리기 전에 확인할 내용", systemImage: "checklist").font(.callout.bold())
                ForEach(Array(items.enumerated()), id: \.offset) { Text("• \($0.element)").font(.callout).fixedSize(horizontal: false, vertical: true) }
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.14)))
        }
    }
}

struct EnhanceToggle: View {
    @ObservedObject var model: AppModel
    var body: some View {
        Toggle("비교·연출 이미지", isOn: $model.enhance)
            .help("쿠팡, 스마트스토어 등의 비슷한 상품과 비교하고 설명에 맞는 이미지를 새로 만들어요. 비교를 포함해 상세페이지는 보통 4~6분, 동영상을 넣은 숏폼은 6~8분쯤 걸려요.")
    }
}
