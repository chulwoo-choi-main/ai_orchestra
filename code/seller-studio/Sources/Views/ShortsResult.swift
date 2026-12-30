import SwiftUI

/// 만든 숏폼의 미리보기와 문구.
struct ShortsResult: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if let folder = model.shortsFolder, let copy = Binding($model.shortsCopy) {
            HStack(alignment: .top, spacing: 20) {
                VideoView(url: Output.file("mp4", in: folder))
                    .aspectRatio(9 / 16, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 12) {
                    TookText(name: "숏폼", seconds: model.shortsRun.took)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            CheckList(items: copy.wrappedValue.checkItems)
                            StepSummary(steps: model.shortsRun.steps)
                            PrepPanel(model: model, staged: model.shortsShots)
                            StrategyPanel(lines: copy.wrappedValue.strategy ?? [])
                            UploadCopy(copy: copy.wrappedValue, notice: model.shortsNotice)
                            ShortsEditor(copy: copy)
                        }
                        .padding(.trailing, 12)
                    }
                    HStack {
                        Button("고친 문구로 다시 만들기") { model.makeShorts(.edited) }.disabled(model.photos.isEmpty || model.isWorking)
                        Button("폴더 열기") { NSWorkspace.shared.activateFileViewerSelecting([Output.file("mp4", in: folder)]) }
                        EditButton(model: model)
                    }
                    EditNote(state: model.editState)
                }
                .frame(maxWidth: .infinity)
            }
            .frame(maxHeight: .infinity)
        }
    }
}

/// 장면, 음성, 자막을 나눠 저장하고 캡컷을 여는 단추.
private struct EditButton: View {
    @ObservedObject var model: AppModel
    var body: some View {
        if case .saving(let value) = model.editState { ProgressView(value: value).frame(width: 90); Text("편집용 파일 만드는 중").font(.callout).foregroundStyle(.secondary) } else {
            Button("캡컷에서 편집") { model.editInCapCut() }.disabled(model.shortsParts == nil || model.isWorking)
                .help("글씨 없는 장면 영상, 음성, 배경음악, 자막을 따로 저장하고 캡컷을 열어요.")
        }
    }
}

private struct EditNote: View {
    let state: AppModel.EditState
    var body: some View {
        switch state {
        case .idle, .saving: EmptyView()
        case .saved: Text(CapCut.app == nil ? "편집용 파일을 저장했어요. 이 맥에 캡컷이 없어 폴더만 열었어요." : "열린 폴더의 파일을 캡컷으로 끌어다 놓으세요. 순서는 '사용 방법.txt'에 있어요.").font(.callout).foregroundStyle(.secondary)
        case .failed(let text): Text(text).font(.callout).foregroundStyle(.orange)
        }
    }
}

/// 올릴 글을 복사하는 단추.
private struct UploadCopy: View {
    let copy: ShortsCopy, notice: String
    @State private var copied: String?

    var body: some View {
        HStack {
            Button(copied == "y" ? "복사했어요" : "유튜브 문구 복사") { copyText(copy.youtubeText + notice); copied = "y" }
            Button(copied == "i" ? "복사했어요" : "인스타그램 문구 복사") { copyText(copy.instagramText + notice); copied = "i" }
        }
    }
}

/// 장면별 문구 고치기.
private struct ShortsEditor: View {
    @Binding var copy: ShortsCopy

    var body: some View {
        Text("장면별 문구").font(.headline)
        Text("[숏폼 생성]을 다시 누르면 디자인과 이미지까지 새로 만들어요. *별표*로 감싼 말은 강조돼요. 목소리만 바꾸려면 위에서 고르고 [고친 문구로 다시 만들기]를 누르세요.").font(.caption).foregroundStyle(.secondary)
        ForEach($copy.scenes.indices, id: \.self) { i in
            VStack(alignment: .leading, spacing: 6) {
                Text("장면 \(i + 1)").font(.callout.bold())
                EditField(title: "작은 말", text: $copy.scenes[i].label)
                EditField(title: "자막", text: $copy.scenes[i].caption)
                EditField(title: "작은 설명", text: $copy.scenes[i].sub)
                EditField(title: "음성", text: $copy.scenes[i].narration)
            }
        }
    }
}

/// 숏폼을 왜 이렇게 구성했는지.
private struct StrategyPanel: View {
    let lines: [String]
    var body: some View {
        if !lines.isEmpty {
            DisclosureGroup("이렇게 구성했어요") {
                VStack(alignment: .leading, spacing: 6) { ForEach(lines, id: \.self) { Text($0).font(.callout) } }
                    .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            }
            .font(.headline)
        }
    }
}
