import SwiftUI

/// 상세페이지에서 지울 영역을 위아래로 끌어서 고르거나, 고칠 글자나 새로 넣을 자리를 누르는 화면. 지운 자리는 위아래가 바로 붙는다.
struct PageEditor: View {
    let model: AppModel
    let cut: PageCut
    @Binding var band: Range<Int>?
    /// 고르고 있는 글자.
    @Binding var chosen: Int?
    /// 새로 넣으려고 누른 자리.
    @Binding var fresh: NewText?
    let isText: Bool
    let scroll: PageScroll
    @State private var grip: Grip?
    /// 끌어서 옮기는 중인 새 글자.
    @State private var carry: Carry?
    @GestureState private var isDragging = false

    /// 끌기 시작한 자리에서 정해지는 것. `fixed`는 움직이지 않는 쪽 끝이다.
    private struct Grip { let start: CGPoint, fixed: Int, isEdge: Bool }
    private struct Carry: Equatable { let id: Int, rect: CGRect; var by: CGSize = .zero }
    /// 이만큼 가까우면 구역 경계에 붙이고, 손잡이를 잡은 것으로 본다(화면 단위).
    private static let snap: CGFloat = 7, reach: CGFloat = 12

    var body: some View {
        GeometryReader { geo in
            let scale = geo.size.width / CGFloat(cut.width)
            ScrollView {
                ZStack(alignment: .topLeading) {
                    ForEach(Array(zip(cut.pieces, cut.tops)), id: \.0) { piece, top in
                        // 위치를 정수로 맞춰 이미지 사이에 선이 보이지 않게 한다.
                        let y = (CGFloat(top) * scale).rounded(), end = (CGFloat(top + piece.rows.count) * scale).rounded()
                        if let image = cut.image(piece) {
                            Image(decorative: image, scale: 1).resizable().interpolation(.high).frame(width: geo.size.width, height: end - y).offset(y: y)
                        }
                    }
                    ForEach(cut.seams, id: \.self) { SeamMark().offset(y: CGFloat($0) * scale - SeamMark.height / 2) }
                    if isText {
                        ForEach(cut.boxes, id: \.id) { box in TextMark(box: carry?.id == box.id ? box.rect.offsetBy(dx: carry!.by.width, dy: carry!.by.height) : box.rect, scale: scale, isChosen: box.id == chosen) }
                        if let fresh, fresh.id == chosen, !cut.boxes.contains(where: { $0.id == fresh.id }) { TextMark(box: CGRect(origin: fresh.point, size: CGSize(width: 24, height: fresh.spot.size * 1.35)), scale: scale, isChosen: true) }
                    }
                    else if let band { BandMark(height: CGFloat(band.count) * scale).offset(y: CGFloat(band.lowerBound) * scale) }
                }
                .frame(width: geo.size.width, height: (CGFloat(cut.height) * scale).rounded(), alignment: .topLeading)
                .background(ScrollFinder(scroll: scroll))
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).updating($isDragging) { _, on, _ in on = true }.onChanged { if isText { carry($0, scale) } else { drag($0, scale) } }.onEnded { if isText { drop($0, scale) } else { finish($0, scale) } })
                .onChange(of: isDragging) { if !isDragging { scroll.stop(); carry = nil } }
                .accessibilityElement().accessibilityLabel(isText ? "상세페이지 편집. 고칠 글자나 글자를 넣을 자리를 누르세요" : "상세페이지 편집. 위아래로 끌어 지울 영역을 고르세요")
            }
        }
    }

    /// 새로 넣은 글자를 잡았으면 테두리를 함께 옮긴다. 원래 있던 글자는 자리를 옮기지 않는다.
    private func carry(_ value: DragGesture.Value, _ scale: CGFloat) {
        guard hypot(value.translation.width, value.translation.height) > 4 else { return }
        if carry == nil, let id = text(at: value.startLocation, scale), PageText.isAdded(id), let box = cut.boxes.first(where: { $0.id == id }) { carry = Carry(id: id, rect: box.rect); chosen = id }
        guard let rect = carry?.rect else { return }
        let x = min(max(value.translation.width / scale, -rect.minX), max(0, CGFloat(cut.width) - rect.width) - rect.minX)
        let y = min(max(value.translation.height / scale, -rect.minY), max(0, CGFloat(cut.height) - rect.height) - rect.minY)
        carry?.by = CGSize(width: x, height: y)
    }

    private func drop(_ value: DragGesture.Value, _ scale: CGFloat) {
        carry(value, scale)
        if let now = carry {
            let rect = now.rect.offsetBy(dx: now.by.width, dy: now.by.height)
            chosen = model.moveText(now.id, to: rect.origin, middle: rect.midY)
            carry = nil
        } else if hypot(value.translation.width, value.translation.height) <= 4 {
            let point = value.startLocation, id = text(at: point, scale)
            fresh = id == nil ? model.newText(at: CGPoint(x: point.x / scale, y: point.y / scale)) : nil
            chosen = id ?? fresh?.id
        }
    }

    /// 누른 자리의 글자. 작은 글자도 누르기 쉽게 조금 벗어난 자리까지 보고, 겹치면 새로 넣은 글자를 먼저 고른다.
    private func text(at point: CGPoint, _ scale: CGFloat) -> Int? {
        let at = CGPoint(x: point.x / scale, y: point.y / scale), near = 8 / scale
        func gap(_ r: CGRect) -> CGFloat { hypot(max(r.minX - at.x, 0, at.x - r.maxX), max(r.minY - at.y, 0, at.y - r.maxY)) }
        return cut.boxes.filter { gap($0.rect) <= near }.min { (gap($0.rect), PageText.isAdded($0.id) ? 0 : 1, $0.rect.width * $0.rect.height) < (gap($1.rect), PageText.isAdded($1.id) ? 0 : 1, $1.rect.width * $1.rect.height) }?.id
    }

    private func drag(_ value: DragGesture.Value, _ scale: CGFloat) {
        // 끌다가 멈춘 앞의 손잡이가 남아 있으면 쓰지 않는다.
        let now = grip.flatMap { $0.start == value.startLocation ? $0 : nil } ?? begin(value.startLocation, scale)
        grip = now
        // 눌렀을 때 조금 흔들린 것은 끌기로 보지 않는다.
        guard now.isEdge || abs(value.translation.height) > 4 else { return }
        move(now, to: value.location.y, scale)
        scroll.follow(value.location.y) { move(now, to: $0, scale) }
    }

    private func move(_ now: Grip, to y: CGFloat, _ scale: CGFloat) {
        let end = snapped(y, scale)
        band = end == now.fixed ? nil : min(now.fixed, end)..<max(now.fixed, end)
    }

    private func finish(_ value: DragGesture.Value, _ scale: CGFloat) {
        if let grip, !grip.isEdge, abs(value.translation.height) <= 4 { band = cut.section(at: Int(value.startLocation.y / scale)) }
        grip = nil
        scroll.stop()
    }

    private func begin(_ start: CGPoint, _ scale: CGFloat) -> Grip {
        let y = start.y
        if let band {
            let top = abs(y - CGFloat(band.lowerBound) * scale), bottom = abs(y - CGFloat(band.upperBound) * scale)
            if min(top, bottom) <= Self.reach { return Grip(start: start, fixed: top < bottom ? band.upperBound : band.lowerBound, isEdge: true) }
        }
        return Grip(start: start, fixed: snapped(y, scale), isEdge: false)
    }

    private func snapped(_ y: CGFloat, _ scale: CGFloat) -> Int {
        let row = min(cut.height, max(0, Int((y / scale).rounded())))
        let near = (cut.tops + [cut.height]).min { abs($0 - row) < abs($1 - row) } ?? row
        return CGFloat(abs(near - row)) * scale <= Self.snap ? near : row
    }
}

/// 누를 수 있는 글자의 테두리. 고른 글자는 진하게 두른다.
private struct TextMark: View {
    let box: CGRect, scale: CGFloat, isChosen: Bool
    var body: some View {
        let area = CGRect(x: box.minX * scale, y: box.minY * scale, width: box.width * scale, height: box.height * scale).insetBy(dx: isChosen ? -7 : -4, dy: isChosen ? -5 : -2)
        // 어두운 바탕에서도 보이게 흰 선을 밑에 깐다.
        RoundedRectangle(cornerRadius: 4).strokeBorder(.white.opacity(0.75), lineWidth: isChosen ? 4 : 1.5)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: isChosen ? 2.5 : 1.5, dash: isChosen ? [] : [4, 3])))
            .background(RoundedRectangle(cornerRadius: 4).fill(Color.accentColor.opacity(isChosen ? 0.1 : 0)))
            .frame(width: area.width, height: area.height).offset(x: area.minX, y: area.minY).allowsHitTesting(false)
    }
}

/// 지우려고 고른 영역. 위아래 손잡이를 끌어 넓히거나 좁힌다.
private struct BandMark: View {
    let height: CGFloat
    var body: some View {
        Rectangle().fill(Color.red.opacity(0.22)).frame(height: height)
            .overlay(alignment: .top) { edge.offset(y: -6) }
            .overlay(alignment: .bottom) { edge.offset(y: 6) }
            .allowsHitTesting(false)
    }
    private var edge: some View {
        ZStack {
            Rectangle().fill(.red).frame(height: 2)
            Capsule().fill(.red).frame(width: 44, height: 12)
            Capsule().fill(.white).frame(width: 18, height: 2)
        }
        .frame(height: 12)
    }
}

/// 잘라 내고 붙인 자리. 편집하는 동안만 보이고 저장되지 않는다.
private struct SeamMark: View {
    static let height: CGFloat = 18
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "scissors").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                .frame(width: 22, height: Self.height).background(Color.accentColor, in: Capsule())
            Line().stroke(Color.accentColor, style: .init(lineWidth: 1.5, dash: [5, 4])).frame(height: 1.5)
        }
        .padding(.leading, 8).frame(height: Self.height).allowsHitTesting(false)
    }
    private struct Line: Shape {
        func path(in rect: CGRect) -> Path { Path { $0.move(to: .init(x: 0, y: rect.midY)); $0.addLine(to: .init(x: rect.maxX, y: rect.midY)) } }
    }
}

/// 편집하는 동안 오른쪽에 놓는 설명과 버튼.
struct PageEditPanel: View {
    @ObservedObject var model: AppModel
    let cut: PageCut
    @Binding var band: Range<Int>?
    @Binding var isText: Bool
    @Binding var chosen: Int?
    @Binding var fresh: NewText?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("편집할 것", selection: $isText) { Text("부분 제거").tag(false); Text("글자 편집").tag(true) }.pickerStyle(.segmented).labelsHidden()
                .onChange(of: isText) { band = nil; if isText { model.openTexts() } }
            if isText { TextEditPanel(model: model, cut: cut, chosen: $chosen, fresh: fresh) } else { removal }
            if let problem = model.detailCutProblem { Text(problem).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            Spacer()
            if PageCut.hasBackup(cut.folder) {
                Button("처음 페이지로 되돌리기") { band = nil; model.restoreDetail() }.help("편집하기 전의 상세페이지로 돌아가요.")
            }
            Text("[완료]를 누르면 저장한 이미지에 반영돼요. 편집하기 전 파일은 결과 폴더의 '\(PageCut.backup)'에 남아요.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("되돌리기") { model.undoDetailCut(); band = nil }.disabled(!cut.isChanged).help("바로 전에 고친 것을 취소해요.")
                Spacer()
                if model.isSavingCut || model.isDrawingTexts { ProgressView().controlSize(.small) }
                Button("취소") { band = nil; model.closeDetailCut() }
                Button("완료") { band = nil; model.saveDetailCut() }.buttonStyle(.borderedProminent).disabled(!cut.isChanged || band != nil || !cut.stale.isEmpty)
            }
        }
        .disabled(model.isSavingCut)
    }

    @ViewBuilder private var removal: some View {
        Text("왼쪽 페이지에서 지울 곳을 위아래로 끌어 고르세요. 한 번 누르면 그 구역 전체가 골라져요. 빨간 손잡이를 끌면 범위를 고칠 수 있어요.")
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        Button { if let band { model.detailCut?.remove(band); self.band = nil } } label: { Label("제거", systemImage: "scissors").padding(.horizontal, 8) }
            .buttonStyle(.borderedProminent).tint(.red).controlSize(.large).disabled(!(band.map(cut.canRemove) ?? false))
        if let band, !cut.canRemove(band) { Text("페이지 전체는 제거할 수 없어요. 남길 부분을 빼고 골라 주세요.").font(.caption).foregroundStyle(.orange) }
        if let band, cut.canRemove(band) { Text("고른 곳은 아직 그대로 있어요. [제거]를 눌러야 잘려요.").font(.caption).foregroundStyle(.secondary) }
        if !cut.seams.isEmpty { Text("제거한 자리는 위아래를 붙였어요. 가위 표시는 편집할 때만 보여요.").font(.caption).foregroundStyle(.secondary) }
    }
}
