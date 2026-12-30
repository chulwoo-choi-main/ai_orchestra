import SwiftUI

/// 만든 상세페이지의 미리보기와 문구.
struct DetailResult: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if let folder = model.detailFolder, let copy = Binding($model.detailCopy) {
            HStack(alignment: .top, spacing: 20) {
                PageView(url: Output.file("jpg", in: folder))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.secondary.opacity(0.25)))
                VStack(alignment: .leading, spacing: 12) {
                    TookText(name: "상세페이지", seconds: model.detailRun.took)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            CheckList(items: copy.wrappedValue.checkItems)
                            StepSummary(steps: model.detailRun.steps)
                            PrepPanel(model: model, staged: model.detailShots)
                            DetailEditor(copy: copy)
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

/// 구역별 문구 고치기.
private struct DetailEditor: View {
    @Binding var copy: DetailCopy

    var body: some View {
        Text("문구").font(.headline)
        Text("[상세페이지 만들기]를 다시 누르면 디자인과 이미지까지 새로 만들어요.").font(.caption).foregroundStyle(.secondary)
        EditField(title: "제목", text: $copy.headline)
        EditField(title: "설명", text: $copy.subheadline)
        ForEach($copy.sections.indices, id: \.self) { i in
            Text("구역 \(i + 1)").font(.callout.bold())
            EditField(title: "작은 말", text: $copy.sections[i].label)
            EditField(title: "제목", text: $copy.sections[i].title)
            EditField(title: "내용", text: $copy.sections[i].body)
            ForEach($copy.sections[i].items.indices, id: \.self) { n in EditField(title: "항목 \(n + 1)", text: $copy.sections[i].items[n]) }
        }
        ForEach($copy.faqs.indices, id: \.self) { i in
            EditField(title: "질문 \(i + 1)", text: $copy.faqs[i].question)
            EditField(title: "답 \(i + 1)", text: $copy.faqs[i].answer)
        }
        ForEach($copy.specs.indices, id: \.self) { i in
            EditField(title: "상품 정보: \(copy.specs[i].label)", text: $copy.specs[i].value)
        }
        Text("칸을 비우면 그 내용은 빠져요. *별표*로 감싼 말은 강조색으로 보여요.").font(.caption).foregroundStyle(.secondary)
    }
}
