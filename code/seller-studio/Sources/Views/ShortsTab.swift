import SwiftUI

// MARK: - 숏폼 탭

struct ShortsTab: View {
    @ObservedObject var model: AppModel
    @StateObject private var preview = VoicePreview()
    @State private var choosing: Bool?
    /// 결과가 있거나 만드는 중이면 미리보기 자리가 넓도록 접어 둔다.
    private var pickerOpen: Binding<Bool> { .init(get: { choosing ?? (model.shortsRun.phase == .idle) }, set: { choosing = $0 }) }

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 20) {
                // 창을 가장 좁게 줄여도 이름이 잘리지 않게 두 줄로 놓는다. 윗줄은 재료와 소리, 아랫줄은 영상을 만드는 방법이다.
                Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 10) {
                    GridRow {
                        EnhanceToggle(model: model)
                        Toggle("음성 안내", isOn: $model.voice)
                        Toggle("배경음악", isOn: $model.music)
                    }
                    GridRow {
                        Toggle("동영상 장면", isOn: $model.motion).disabled(!Motion.isInstalled)
                            .help(Motion.isInstalled ? "사진을 진짜 움직이는 장면으로 만들어요. 한 장면에 15~30초쯤 더 걸려요." : "code/seller-studio 폴더의 install-video.sh를 실행하면 쓸 수 있어요.")
                        Toggle("사람이 쓰는 영상", isOn: $model.live).disabled(!LivePerson.isReady)
                            .help(LivePerson.isReady ? "AI가 그린 사람이 상품을 들고, 마시고, 메는 동작으로 영상을 채워요. 글자가 인쇄된 상품은 글자가 깨지지 않게 앞에 두고, 사람은 그 뒤에서 움직여요. 켜면 [비교·연출 이미지]와 [동영상 장면]도 함께 켜져요." : "code/seller-studio 폴더의 install-image.sh와 install-video.sh를 실행하면 쓸 수 있어요.")
                        Toggle("빠르게 만들기", isOn: $model.fast)
                            .help("비슷한 상품을 새로 비교하지 않고, 새 이미지를 적게 그려요. 검사에서 떨어진 이미지는 다시 그리지 않고 등록한 사진으로 채워요. [동영상 장면]도 켜면 그만큼 더 걸려요.")
                    }
                }
                Spacer()
                Button { model.makeShorts(.ai) } label: { Text("숏폼 생성").padding(.horizontal, 10) }
                    .buttonStyle(.borderedProminent).controlSize(.large).disabled(model.photos.isEmpty || model.isReadingReference || model.cleaning != nil)
            }
            .disabled(model.isWorking)
            ReferenceBar(model: model).disabled(model.isWorking)
            if model.voice { VoicePicker(model: model, preview: preview, open: pickerOpen).disabled(model.isWorking) }
            Divider()
            StatusArea(run: model.shortsRun, hasPhotos: !model.photos.isEmpty,
                       guide: "[숏폼 생성]을 누르면 유튜브 쇼츠와 인스타그램 릴스에 올릴 영상을 만들어요.",
                       retry: { model.makeShorts(.ai) }, basic: { model.makeShorts(.basic) }, cancel: model.shortsRun.cancel) { ShortsResult(model: model) }
        }
        .onChange(of: model.isWorking) { _, working in if working { preview.stop(); choosing = nil } }
        .onChange(of: model.voice) { _, on in if !on { preview.stop() } }
        .onDisappear { preview.stop() }
    }
}
