import SwiftUI

/// 만든 상세페이지의 미리보기와 문구. 전에 만든 페이지를 열었으면 문구 대신 설명을 놓는다.
struct DetailResult: View {
    @ObservedObject var model: AppModel
    /// 편집하면서 지우려고 고른 영역.
    @State private var band: Range<Int>?
    @State private var isText = false
    @State private var chosen: Int?
    @State private var fresh: NewText?
    @State private var scroll = PageScroll()

    var body: some View {
        if let folder = model.shownPage {
            HStack(alignment: .top, spacing: 20) {
                Group {
                    if let cut = model.detailCut { PageEditor(model: model, cut: cut, band: $band, chosen: $chosen, fresh: $fresh, isText: isText && model.detailSheet != nil, scroll: scroll) } else {
                        PageView(url: Output.file("jpg", in: folder), scroll: scroll).overlay(alignment: .topTrailing) { editButton }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.secondary.opacity(0.25)))
                Group {
                    if let cut = model.detailCut { PageEditPanel(model: model, cut: cut, band: $band, isText: $isText, chosen: $chosen, fresh: $fresh) }
                    else if let past = model.past { PastDetails(model: model, page: past) }
                    else if let copy = Binding($model.detailCopy) { details(folder, copy) }
                }
                .frame(width: 320)
            }
            .frame(maxHeight: .infinity)
        }
    }

    /// 페이지가 흰색이거나 창이 뒤에 있어도 단추가 묻히지 않게 짙은 바탕을 깐다.
    private var editButton: some View {
        Button { (band, isText, chosen, fresh) = (nil, false, nil, nil); model.openDetailCut() } label: {
            Label("편집", systemImage: "pencil").font(.body.weight(.semibold)).foregroundStyle(.white)
                .padding(.horizontal, 16).padding(.vertical, 8).background(Color(white: 0.16), in: Capsule()).contentShape(Capsule())
        }
        .buttonStyle(.plain).padding(12).disabled(model.isWorking).help("필요 없는 부분을 제거하거나, 글자를 고치고 새로 넣어요.")
    }

    private func details(_ folder: URL, _ copy: Binding<DetailCopy>) -> some View {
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
            UploadHint()
            if PageCut.hasBackup(folder) { Text("다시 만들면 편집에서 제거한 부분과 고친 글자는 들어가지 않아요.").font(.caption).foregroundStyle(.secondary) }
            if let problem = model.detailCutProblem { Text(problem).font(.caption).foregroundStyle(.red) }
            HStack {
                Button("고친 문구로 다시 만들기") { model.makeDetail(.edited) }.disabled(model.photos.isEmpty || model.isWorking)
                OpenFolderButton(folder: folder)
            }
        }
    }
}

struct UploadHint: View {
    var body: some View { Text("쇼핑몰에는 '나눠 올리기' 폴더의 이미지를 번호 순서대로 올리세요.").font(.caption).foregroundStyle(.secondary) }
}

struct OpenFolderButton: View {
    let folder: URL
    var body: some View { Button("폴더 열기") { NSWorkspace.shared.activateFileViewerSelecting([Output.file("jpg", in: folder)]) } }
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
