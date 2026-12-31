import Foundation

/// 만든 상세페이지에서 필요 없는 영역을 제거한다. 전에 만든 페이지도 열어서 편집한다.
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

    func closeDetailCut() { (detailCut, detailCutProblem) = (nil, nil) }

    func saveDetailCut() { if let cut = detailCut { store { try cut.save() } } }

    func restoreDetail() { if let folder = detailCut?.folder { store { try PageCut.restore(folder) } } }

    /// 긴 이미지를 저장하는 동안 화면이 멈추지 않게 따로 돌린다. 실패하면 편집하던 것을 그대로 둔다.
    private func store(_ work: @escaping @Sendable () throws -> Void) {
        guard !isSavingCut else { return }
        (isSavingCut, detailCutProblem) = (true, nil)
        Task {
            do {
                try await Task.detached(operation: work).value
                detailCut = nil
            } catch { detailCutProblem = error.localizedDescription }
            isSavingCut = false
        }
    }
}
