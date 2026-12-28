import SwiftUI

// MARK: - 공통

/// "4분 5초"처럼 읽기 쉽게 쓴 시간.
func clock(_ seconds: TimeInterval) -> String {
    let s = max(0, Int(seconds))
    return s < 60 ? "\(s)초" : "\(s / 60)분 \(s % 60)초"
}

struct TookText: View {
    let seconds: TimeInterval?
    var body: some View {
        if let seconds { Label("만드는 데 \(clock(max(1, seconds))) 걸렸어요", systemImage: "clock").font(.caption).foregroundStyle(.secondary) }
    }
}

struct StatusArea<Result: View>: View {
    let phase: Phase
    let start: Date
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
            .help("쿠팡, 스마트스토어 등의 비슷한 상품과 비교하고 설명에 맞는 이미지를 새로 만들어요. 비교를 포함해 보통 5~10분 걸려요.")
    }
}
