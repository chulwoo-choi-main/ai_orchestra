import Foundation

/// 만든 상세페이지의 편집을 열고, 저장하고, 되돌린다. 전에 만든 페이지도 열어서 편집한다.
extension AppModel {
    func openPast(_ page: PastPage) {
        guard !isWorking, detailCut == nil else { return }
        detailCutProblem = nil
        // 이번에 만든 결과를 골랐으면 문구까지 고칠 수 있는 원래 화면으로 돌아간다.
        past = page.folder.path == detailFolder?.path ? nil : page
    }

    func closePast() { (past, detailCutProblem) = (nil, nil) }

    func openDetailCut() {
        guard let folder = shownPage, !isSavingCut else { return }
        detailCutProblem = nil
        do { detailCut = try PageCut(folder: folder) } catch { detailCutProblem = error.localizedDescription }
    }

    func closeDetailCut() { (detailCut, detailSheet, detailCutProblem) = (nil, nil, nil) }

    func saveDetailCut() {
        guard let cut = detailCut else { return }
        let sheet = detailSheet
        // 잘라 낸 곳이 없으면 글자가 살아 있는 HTML을 남긴다.
        store({ cut.isWhole && !cut.texts.isEmpty ? try await sheet?.html(cut.texts) : nil }) { try cut.save(text: $0) }
    }

    func restoreDetail() { if let folder = detailCut?.folder { store { _ in try PageCut.restore(folder) } } }

    /// 긴 이미지를 저장하는 동안 화면이 멈추지 않게 따로 돌린다. 실패하면 편집하던 것을 그대로 둔다.
    private func store(_ text: @escaping () async throws -> String? = { nil }, _ work: @escaping @Sendable (String?) throws -> Void) {
        guard !isSavingCut else { return }
        (isSavingCut, detailCutProblem) = (true, nil)
        Task {
            do {
                let text = try await text()
                try await Task.detached { try work(text) }.value
                (detailCut, detailSheet) = (nil, nil)
            } catch { detailCutProblem = error.localizedDescription }
            isSavingCut = false
        }
    }
}
