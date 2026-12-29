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
            .disabled(model.isWorking)
            Divider()
            StatusArea(phase: model.detailPhase, start: model.detailStart, log: model.detailLog, hasPhotos: !model.photos.isEmpty,
                       guide: "[상세페이지 만들기]를 누르면 쇼핑몰에 올릴 상세페이지를 만들어요.",
                       retry: { model.makeDetail(.ai) }, basic: { model.makeDetail(.basic) }, cancel: model.cancelDetail) { result }
        }
    }

    @ViewBuilder private var result: some View {
        if let folder = model.detailFolder, let copy = Binding($model.detailCopy) {
            HStack(alignment: .top, spacing: 20) {
                PageView(url: Output.file("jpg", in: folder))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.secondary.opacity(0.25)))
                VStack(alignment: .leading, spacing: 12) {
                    TookText(name: "상세페이지", seconds: model.detailTook)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            CheckList(items: copy.wrappedValue.checkItems)
                            StepSummary(steps: model.detailSteps)
                            PrepPanel(model: model, staged: model.detailShots)
                            Text("문구").font(.headline)
                            Text("[상세페이지 만들기]를 다시 누르면 디자인과 이미지까지 새로 만들어요.").font(.caption).foregroundStyle(.secondary)
                            EditField(title: "제목", text: copy.headline)
                            EditField(title: "설명", text: copy.subheadline)
                            ForEach(copy.sections.indices, id: \.self) { i in
                                Text("구역 \(i + 1)").font(.callout.bold())
                                EditField(title: "작은 말", text: copy.sections[i].label)
                                EditField(title: "제목", text: copy.sections[i].title)
                                EditField(title: "내용", text: copy.sections[i].body)
                                ForEach(copy.sections[i].items.indices, id: \.self) { n in EditField(title: "항목 \(n + 1)", text: copy.sections[i].items[n]) }
                            }
                            ForEach(copy.faqs.indices, id: \.self) { i in
                                EditField(title: "질문 \(i + 1)", text: copy.faqs[i].question)
                                EditField(title: "답 \(i + 1)", text: copy.faqs[i].answer)
                            }
                            ForEach(copy.specs.indices, id: \.self) { i in
                                EditField(title: "상품 정보: \(copy.wrappedValue.specs[i].label)", text: copy.specs[i].value)
                            }
                            Text("칸을 비우면 그 내용은 빠져요. *별표*로 감싼 말은 강조색으로 보여요.").font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(.trailing, 12)
                    }
                    Text("쇼핑몰에는 '나눠 올리기' 폴더의 이미지를 번호 순서대로 올리세요.").font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Button("고친 문구로 다시 만들기") { model.makeDetail(.edited) }.disabled(model.photos.isEmpty || model.isWorking)
                        Button("폴더 열기") { NSWorkspace.shared.activateFileViewerSelecting([Output.file("jpg", in: folder)]) }
                    }
                }
                .frame(width: 320)
            }
            .frame(maxHeight: .infinity)
        }
    }
}
