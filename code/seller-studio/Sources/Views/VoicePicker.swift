import SwiftUI

/// 목소리를 하나씩 들어 보고 고르는 칸. 접으면 고른 목소리만 보인다.
struct VoicePicker: View {
    @ObservedObject var model: AppModel
    @ObservedObject var preview: VoicePreview
    @Binding var open: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "waveform").font(.title3).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text("AI 목소리").font(.callout.bold())
                    Text(open ? "들어 보고 고르세요. 다음에 만들 때도 이 목소리를 써요." : "\(model.speaker.kind.name) \(model.speaker.kind.person) · \(speed)")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if !open { playButton(model.speaker.kind) }
                Button(open ? "접기" : "목소리 고르기") { open.toggle() }
            }
            if open {
                group("말하듯 자연스러운 목소리", "녹음이 30초~1분쯤 더 걸려요", Voice.natural, columns: 4)
                group("또박또박 읽는 목소리", "빠르게 만들어요", Voice.clear, columns: 5)
                HStack(spacing: 12) {
                    Text("말 빠르기").font(.callout)
                    Slider(value: $model.speaker.speed, in: Voice.speeds, step: 0.05).labelsHidden().accessibilityLabel("말 빠르기")
                    Text(speed).font(.callout).monospacedDigit().frame(width: 52, alignment: .trailing)
                }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
        .onChange(of: model.speaker.speed) { _, new in preview.change(speed: new) }
    }

    private var speed: String { String(format: "%.2f배", model.speaker.speed) }

    private func group(_ title: String, _ note: String, _ kinds: [Voice.Kind], columns: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title).font(.caption.bold())
                Text(note).font(.caption).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 8) {
                ForEach(kinds) { card($0) }
            }
        }
    }

    private func card(_ kind: Voice.Kind) -> some View {
        let picked = model.speaker.id == kind.id
        return HStack(spacing: 4) {
            Button { model.speaker.id = kind.id } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(kind.name).font(.callout.bold())
                    Text("\(kind.person) · \(kind.id)").font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(kind.use)
            .accessibilityLabel("\(kind.name) \(kind.person) 목소리, \(kind.use)")
            .accessibilityAddTraits(picked ? .isSelected : [])
            playButton(kind)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 8).fill(picked ? Color.accentColor.opacity(0.18) : Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(picked ? Color.accentColor : Color.secondary.opacity(0.25), lineWidth: picked ? 2 : 1))
    }

    private func playButton(_ kind: Voice.Kind) -> some View {
        let on = preview.playing == kind.id
        return Button { preview.toggle(kind.id, speed: model.speaker.speed) } label: {
            Image(systemName: on ? "stop.circle.fill" : "play.circle.fill").font(.title2).foregroundStyle(Color.accentColor).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(on ? "\(kind.name) 목소리 멈추기" : "\(kind.name) 목소리 들어 보기")
    }
}
