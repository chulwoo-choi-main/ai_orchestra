import SwiftUI

/// 사진에서 이물질과 워터마크를 지울지 고르고, 미리 지워 본다.
struct CleanPanel: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("이물질·워터마크 지우기", isOn: $model.tidy).disabled(!ImageEngine.isInstalled || model.isBusy)
                .help(ImageEngine.isInstalled ? "만들기 전에 워터마크, 날짜, 스티커, 먼지, 머리카락, 비닐을 찾아 지워요." : "code/seller-studio 폴더의 install-image.sh를 실행하면 쓸 수 있어요.")
            if model.tidy, !model.photos.isEmpty {
                if let text = model.cleaning {
                    HStack(alignment: .top, spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(text).font(.caption).foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                        Button("취소", action: model.cancelCleaning).controlSize(.small)
                    }
                } else if model.photos.contains(where: { model.cleaned[$0.digest] == nil }) {
                    Button("지금 지우고 확인하기", action: model.cleanNow).controlSize(.small).disabled(model.isBusy)
                } else {
                    let count = model.photos.filter { model.cleaned[$0.digest]?.image != nil }.count
                    Text(count == 0 ? "지운 사진이 없어요." : "사진 \(count)장에서 지웠어요. 사진을 누르면 원본과 비교할 수 있어요.").font(.caption).foregroundStyle(.secondary)
                }
                if let problem = model.cleanProblem { Text(problem).font(.caption).foregroundStyle(.red) }
            }
            Text("직접 찍었거나 쓸 권리가 있는 사진에만 사용해 주세요. 상품의 흠집이나 얼룩은 지우지 않아요.").font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// 원본과 지운 사진을 나란히 보고 어느 쪽을 쓸지 고른다.
struct CleanCompare: View {
    @ObservedObject var model: AppModel
    let photo: Photo
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let result = model.cleaned[photo.digest], original = model.keepOriginal.contains(photo.digest)
        VStack(alignment: .leading, spacing: 14) {
            Text("원본과 비교").font(.headline)
            HStack(spacing: 16) {
                side("원본", photo.image, chosen: original || result?.image == nil)
                if let image = result?.image { side("지운 사진", image, chosen: !original) }
            }
            if let result, !result.removed.isEmpty { Text("지운 것: \(result.removed.joined(separator: ", "))").font(.callout) }
            if let result, !result.left.isEmpty { Text("깨끗하게 지우지 못해 원본을 그대로 써요: \(result.left.joined(separator: ", "))").font(.callout) }
            Text("지운 자리는 AI가 새로 그린 것이라, 상품이 실제와 같은지 확인해 주세요.").font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("다음에 다시 지우기") { model.forgetClean(photo); dismiss() }
                Spacer()
                if result?.image != nil {
                    Button(original ? "지운 사진 쓰기" : "원본 쓰기") { model.toggleOriginal(photo) }
                }
                Button("닫기") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .disabled(model.isBusy)
        }
        .padding(20).frame(width: 720)
    }

    private func side(_ title: String, _ image: CGImage, chosen: Bool) -> some View {
        VStack(spacing: 6) {
            Image(decorative: image, scale: 1).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 420)
                .overlay(Rectangle().strokeBorder(chosen ? Color.accentColor : Color.secondary.opacity(0.25), lineWidth: chosen ? 3 : 1))
            Text(chosen ? "\(title) (사용 중)" : title).font(.callout)
        }
    }
}
