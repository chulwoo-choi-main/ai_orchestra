import Foundation

/// 상세페이지의 글자를 고친다. 고칠 때마다 그 구역만 다시 그려 바로 보여 준다.
extension AppModel {
    /// 글자 편집을 처음 누르면 원래 페이지를 연다. 한 번 열면 편집을 마칠 때까지 그대로 쓴다.
    func openTexts() {
        guard let cut = detailCut, detailSheet == nil, !isOpeningTexts else { return }
        guard let page = cut.page else { detailCutProblem = "이 페이지는 예전 방식으로 잘라 내서 글자를 고칠 수 없어요. [처음 페이지로 되돌리기]를 누르면 고칠 수 있어요."; return }
        (isOpeningTexts, detailCutProblem) = (true, nil)
        Task {
            do {
                let (sheet, layouts) = try await TextSheet.open(cut, page)
                // 여는 동안 편집을 닫았으면 버린다.
                if detailCut?.folder == cut.folder { detailCut?.place(layouts); detailSheet = sheet }
            } catch { if detailCut?.folder == cut.folder { detailCutProblem = error.localizedDescription } }
            isOpeningTexts = false
        }
    }

    func editText(_ id: Int, _ step: String, _ change: (inout TextEdit) -> Void) {
        detailCut?.edit(id, step, change)
        drawTexts()
    }

    /// 누른 자리에 새 글자를 넣을 준비를 한다. 글을 적기 전에는 아무것도 바뀌지 않는다.
    func newText(at point: CGPoint) -> NewText? {
        let size = 40.0
        guard let cut = detailCut, let sheet = detailSheet, let (section, row) = cut.place(at: Int(point.y - size * 0.68)), let id = cut.freshID(section) else { return nil }
        return NewText(id: id, spot: spot(cut, sheet, section, x: point.x, row: row, size: size), point: CGPoint(x: point.x, y: max(0, point.y - size * 0.68)))
    }

    /// 그 자리의 바탕에서 잘 보이는 색으로 시작한다.
    private func spot(_ cut: PageCut, _ sheet: TextSheet, _ section: Int, x: Double, row: Int, size: Double) -> TextSpot {
        let ground = cut.ground(section, x: x, row: row, size: size), accent = sheet.accent.flatMap(RGB.init(hex:)) ?? ground.textColor
        return TextSpot(x: x, y: Double(sheet.original(row, section, now: cut.sources[section].layout)), size: size, color: ground.textColor.hex.lowercased(), accent: accent.readable(on: ground).hex.lowercased())
    }

    /// 새로 넣은 글자를 끌어다 놓은 자리로 옮긴다. `origin`은 페이지에서의 왼쪽 위, `middle`은 가운데 높이다.
    func moveText(_ id: Int, to origin: CGPoint, middle: CGFloat) -> Int {
        guard var cut = detailCut, let sheet = detailSheet, let old = cut.texts[id]?.spot, let (section, row) = cut.place(at: Int(middle)) else { return id }
        let new = cut.move(id, to: spot(cut, sheet, section, x: max(0, origin.x), row: max(0, row - Int(middle - origin.y)), size: old.size), section: section)
        detailCut = cut
        drawTexts()
        return new
    }

    func dropBlankText(_ id: Int) {
        detailCut?.dropBlank(id)
        drawTexts()
    }

    func undoDetailCut() {
        detailCut?.undo()
        drawTexts()
    }

    /// 아직 그리지 않은 구역을 차례로 그린다. 그리는 동안 또 고치면 이어서 다시 그린다.
    func drawTexts() {
        guard let sheet = detailSheet, !isDrawingTexts, detailCut?.stale.isEmpty == false else { return }
        (isDrawingTexts, detailCutProblem) = (true, nil)
        Task {
            do { while detailSheet === sheet, var cut = detailCut, let i = cut.stale.first {
                let edits = cut.wanted(i), drawn = try await sheet.draw(cut.texts, section: i)
                guard detailSheet === sheet, let now = detailCut else { break }
                cut = now
                cut.redraw(i, edits, drawn)
                detailCut = cut
            } } catch { detailCutProblem = error.localizedDescription }
            isDrawingTexts = false
            // 그리는 사이 다른 페이지를 열어 고쳤으면 그쪽을 그린다.
            if detailCutProblem == nil { drawTexts() }
        }
    }
}

/// 넣으려고 자리만 고른 글자. `point`는 페이지에서의 왼쪽 위다.
struct NewText: Equatable { let id: Int, spot: TextSpot, point: CGPoint }

extension TextSheet {
    /// 페이지에서 처음 나오는 강조색.
    var accent: String? { texts.keys.sorted().lazy.compactMap { self.texts[$0]?.accent }.first }

    /// 편집하던 페이지를 열고, 글자마다 지금 놓인 자리를 잰다.
    static func open(_ cut: PageCut, _ page: URL) async throws -> (TextSheet, [TextLayout]) {
        let sheet = try await TextSheet(page: page, width: cut.width, heights: cut.sources.map { $0.edits.isEmpty ? $0.image.height : nil })
        return (sheet, try await sheet.layouts(cut.texts, of: Array(cut.sources.indices)))
    }
}
