import SwiftUI

// MARK: - 상세페이지 탭

struct DetailTab: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 20) {
                EnhanceToggle(model: model)
                Picker("가로 폭", selection: $model.pageWidth) {
                    Text("스마트스토어 (860px)").tag(860)
                    Text("쿠팡 (780px)").tag(780)
                }
                .pickerStyle(.radioGroup).horizontalRadioGroupLayout()
                Spacer()
                Button { model.makeDetail(.ai) } label: { Text("상세페이지 만들기").padding(.horizontal, 10) }
                    .buttonStyle(.borderedProminent).controlSize(.large).disabled(model.photos.isEmpty || model.cleaning != nil)
            }
            .disabled(model.isWorking || model.detailCut != nil)
            Divider()
            HStack { PastPagesButton(model: model); Spacer() }.disabled(model.isWorking || model.detailCut != nil)
            if model.past != nil { DetailResult(model: model).id(model.past) } else { status }
        }
    }

    private var status: some View {
        StatusArea(run: model.detailRun, hasPhotos: !model.photos.isEmpty, isBusy: model.isBusy,
                   guide: "[상세페이지 만들기]를 누르면 쇼핑몰에 올릴 상세페이지를 만들어요.",
                   retry: { model.makeDetail(.ai) }, basic: { model.makeDetail(.basic) }, cancel: model.detailRun.cancel) { DetailResult(model: model) }
    }
}
