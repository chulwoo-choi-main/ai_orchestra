import SwiftUI

/// 구성을 따라 할 참고영상을 넣는 칸.
struct ReferenceBar: View {
    @ObservedObject var model: AppModel
    @State private var targeted = false

    var body: some View {
        HStack(spacing: 12) {
            if let video = model.reference, let first = video.cuts.first?.frames.first {
                Image(decorative: first, scale: 1).resizable().aspectRatio(contentMode: .fit).frame(height: 48).clipShape(RoundedRectangle(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 2) {
                    Text(video.name).font(.callout.bold()).lineLimit(1).truncationMode(.middle)
                    Text("참고영상 · 장면 \(video.cuts.count)개 · \(Int(video.seconds.rounded()))초\(video.merged ? " · 비슷한 장면은 합쳤어요" : "")").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if model.isReadingReference { ProgressView().controlSize(.small) }
                Button("바꾸기", action: model.pickReference)
                Button("빼기", action: model.removeReference)
            } else {
                Image(systemName: "film").font(.title3).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text("참고영상 (선택)").font(.callout.bold())
                    Text(model.isReadingReference ? "장면이 바뀌는 곳을 찾고 있어요" : "넣으면 장면 순서, 길이, 구도를 따라 내 상품으로 새로 만들어요.").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if model.isReadingReference { ProgressView().controlSize(.small) }
                Button("영상 넣기", action: model.pickReference).disabled(model.isReadingReference)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(targeted ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.08)))
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            model.setReference(url)
            return true
        } isTargeted: { targeted = $0 }
    }
}
