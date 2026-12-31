import SwiftUI

/// 전에 만든 상세페이지를 골라 여는 버튼.
struct PastPagesButton: View {
    @ObservedObject var model: AppModel
    @State private var isOpen = false

    var body: some View {
        Button { isOpen = true } label: { Label("전에 만든 페이지 열기", systemImage: "clock.arrow.circlepath") }
            .popover(isPresented: $isOpen, arrowEdge: .bottom) { PastList(shown: model.shownPage) { isOpen = false; model.openPast($0) } }
    }
}

/// 열 때마다 결과 폴더를 새로 읽어 보여 주는 목록.
private struct PastList: View {
    let shown: URL?
    let open: (PastPage) -> Void
    @State private var pages = PastPage.all()

    /// 뒤에 있는 화면이 비쳐도 글씨가 잘 보이게 바탕을 채운다.
    var body: some View { list.background(Color(nsColor: .windowBackgroundColor)) }

    @ViewBuilder private var list: some View {
        if pages.isEmpty {
            Text("아직 만든 상세페이지가 없어요.").foregroundStyle(.secondary).padding(24)
        } else {
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(pages) { page in PastRow(page: page, isShown: page.folder.path == shown?.path) { open(page) } }
                }
                .padding(8)
            }
            .frame(width: 400, height: min(420, CGFloat(pages.count) * 78 + 14))
        }
    }
}

private struct PastRow: View {
    let page: PastPage, isShown: Bool
    let open: () -> Void
    @State private var cover: CGImage?
    @State private var isOver = false

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                Rectangle().fill(Color.secondary.opacity(0.12)).frame(width: 60, height: 60)
                    .overlay(alignment: .top) { if let cover { Image(decorative: cover, scale: 1).resizable().scaledToFill() } }
                    .frame(width: 60, height: 60, alignment: .top).clipShape(RoundedRectangle(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 4) {
                    Text(page.title).lineLimit(1)
                    Text(page.isEdited ? "\(page.when), 편집함" : page.when).font(.callout).monospacedDigit().foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if isShown { Image(systemName: "checkmark").foregroundStyle(Color.accentColor).accessibilityLabel("지금 보는 페이지") }
            }
            .padding(8).background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(isOver ? 0.14 : 0))).contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { isOver = $0 }.help(page.folder.lastPathComponent)
        .task { cover = await Task.detached { [page] in page.cover() }.value }
    }
}

/// 전에 만든 페이지를 볼 때 오른쪽에 놓는 설명과 버튼.
struct PastDetails: View {
    @ObservedObject var model: AppModel
    let page: PastPage

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(page.title).font(.headline).fixedSize(horizontal: false, vertical: true)
            Text("\(page.when)에 만든 페이지예요.").font(.callout).monospacedDigit().foregroundStyle(.secondary)
            Text("필요 없는 부분은 [편집]을 눌러 제거하세요. 문구는 만들었을 때만 고칠 수 있어요.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let problem = model.detailCutProblem { Text(problem).font(.caption).foregroundStyle(.red) }
            Spacer()
            UploadHint()
            HStack {
                Button("닫기") { model.closePast() }
                OpenFolderButton(folder: page.folder)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
