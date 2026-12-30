import SwiftUI

// MARK: - 숏폼 탭

struct ShortsTab: View {
    @ObservedObject var model: AppModel
    @State private var copied: String?
    @StateObject private var preview = VoicePreview()
    @State private var choosing: Bool?
    /// 결과가 있거나 만드는 중이면 미리보기 자리가 넓도록 접어 둔다.
    private var pickerOpen: Binding<Bool> { .init(get: { choosing ?? (model.shortsPhase == .idle) }, set: { choosing = $0 }) }

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 20) {
                EnhanceToggle(model: model)
                Toggle("음성 안내", isOn: $model.voice)
                Toggle("배경음악", isOn: $model.music)
                Toggle("동영상 장면", isOn: .init(get: { model.motion && !model.fast }, set: { model.motion = $0 })).disabled(!Motion.isInstalled || model.fast)
                    .help(Motion.isInstalled ? "사진을 진짜 움직이는 장면으로 만들어요. 한 장면에 15초쯤 더 걸려요." : "code/seller-studio 폴더의 install-video.sh를 실행하면 쓸 수 있어요.")
                Toggle("빠르게 만들기", isOn: $model.fast)
                    .help("비슷한 상품을 새로 비교하지 않고, 사진이 천천히 움직이는 장면으로 만들어요. 검사에서 떨어진 이미지는 다시 그리지 않고 등록한 사진으로 채워요.")
                Spacer()
                Button { model.makeShorts(.ai) } label: { Text("숏폼 생성").padding(.horizontal, 10) }
                    .buttonStyle(.borderedProminent).controlSize(.large).disabled(model.photos.isEmpty || model.isReadingReference || model.cleaning != nil)
            }
            .disabled(model.isWorking)
            ReferenceBar(model: model).disabled(model.isWorking)
            if model.voice { VoicePicker(model: model, preview: preview, open: pickerOpen).disabled(model.isWorking) }
            Divider()
            StatusArea(phase: model.shortsPhase, start: model.shortsStart, log: model.shortsLog, hasPhotos: !model.photos.isEmpty,
                       guide: "[숏폼 생성]을 누르면 유튜브 쇼츠와 인스타그램 릴스에 올릴 영상을 만들어요.",
                       retry: { model.makeShorts(.ai) }, basic: { model.makeShorts(.basic) }, cancel: model.cancelShorts) { result }
        }
        .onChange(of: model.isWorking) { _, working in if working { preview.stop(); choosing = nil } }
        .onChange(of: model.voice) { _, on in if !on { preview.stop() } }
        .onDisappear { preview.stop() }
    }

    @ViewBuilder private var result: some View {
        if let folder = model.shortsFolder, let copy = Binding($model.shortsCopy) {
            HStack(alignment: .top, spacing: 20) {
                VideoView(url: Output.file("mp4", in: folder))
                    .aspectRatio(9 / 16, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 12) {
                    TookText(name: "숏폼", seconds: model.shortsTook)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            CheckList(items: copy.wrappedValue.checkItems)
                            StepSummary(steps: model.shortsSteps)
                            PrepPanel(model: model, staged: model.shortsShots)
                            StrategyPanel(lines: copy.wrappedValue.strategy ?? [])
                            HStack {
                                Button(copied == "y" ? "복사했어요" : "유튜브 문구 복사") { copyText(copy.wrappedValue.youtubeText + model.shortsNotice); copied = "y" }
                                Button(copied == "i" ? "복사했어요" : "인스타그램 문구 복사") { copyText(copy.wrappedValue.instagramText + model.shortsNotice); copied = "i" }
                            }
                            Text("장면별 문구").font(.headline)
                            Text("[숏폼 생성]을 다시 누르면 디자인과 이미지까지 새로 만들어요. *별표*로 감싼 말은 강조돼요. 목소리만 바꾸려면 위에서 고르고 [고친 문구로 다시 만들기]를 누르세요.").font(.caption).foregroundStyle(.secondary)
                            ForEach(copy.scenes.indices, id: \.self) { i in
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("장면 \(i + 1)").font(.callout.bold())
                                    EditField(title: "작은 말", text: copy.scenes[i].label)
                                    EditField(title: "자막", text: copy.scenes[i].caption)
                                    EditField(title: "작은 설명", text: copy.scenes[i].sub)
                                    EditField(title: "음성", text: copy.scenes[i].narration)
                                }
                            }
                        }
                        .padding(.trailing, 12)
                    }
                    HStack {
                        Button("고친 문구로 다시 만들기") { model.makeShorts(.edited) }.disabled(model.photos.isEmpty || model.isWorking)
                        Button("폴더 열기") { NSWorkspace.shared.activateFileViewerSelecting([Output.file("mp4", in: folder)]) }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .frame(maxHeight: .infinity)
        }
    }
}
