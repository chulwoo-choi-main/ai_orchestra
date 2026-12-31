import SwiftUI

/// 상세페이지에서 지울 영역을 위아래로 끌어서 고르는 화면. 지운 자리는 위아래가 바로 붙는다.
struct PageEditor: View {
    let cut: PageCut
    @Binding var band: Range<Int>?
    let scroll: PageScroll
    @State private var grip: Grip?
    @GestureState private var isDragging = false

    /// 끌기 시작한 자리에서 정해지는 것. `fixed`는 움직이지 않는 쪽 끝이다.
    private struct Grip { let start: CGPoint, fixed: Int, isEdge: Bool }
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
                    if let band { BandMark(height: CGFloat(band.count) * scale).offset(y: CGFloat(band.lowerBound) * scale) }
                }
                .frame(width: geo.size.width, height: (CGFloat(cut.height) * scale).rounded(), alignment: .topLeading)
                .background(ScrollFinder(scroll: scroll))
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).updating($isDragging) { _, on, _ in on = true }.onChanged { drag($0, scale) }.onEnded { finish($0, scale) })
                .onChange(of: isDragging) { if !isDragging { scroll.stop() } }
                .accessibilityElement().accessibilityLabel("상세페이지 편집. 위아래로 끌어 지울 영역을 고르세요")
            }
        }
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

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("필요 없는 부분 제거").font(.headline)
            Text("왼쪽 페이지에서 지울 곳을 위아래로 끌어 고르세요. 한 번 누르면 그 구역 전체가 골라져요. 빨간 손잡이를 끌면 범위를 고칠 수 있어요.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button { if let band { model.detailCut?.remove(band); self.band = nil } } label: { Label("제거", systemImage: "scissors").padding(.horizontal, 8) }
                    .buttonStyle(.borderedProminent).tint(.red).controlSize(.large).disabled(!(band.map(cut.canRemove) ?? false))
                Button("되돌리기") { model.detailCut?.undo(); band = nil }.controlSize(.large).disabled(!cut.isChanged)
            }
            if let band, !cut.canRemove(band) { Text("페이지 전체는 제거할 수 없어요. 남길 부분을 빼고 골라 주세요.").font(.caption).foregroundStyle(.orange) }
            if let band, cut.canRemove(band) { Text("고른 곳은 아직 그대로 있어요. [제거]를 눌러야 잘려요.").font(.caption).foregroundStyle(.secondary) }
            if cut.isChanged { Text("제거한 자리는 위아래를 붙였어요. 가위 표시는 편집할 때만 보여요.").font(.caption).foregroundStyle(.secondary) }
            if let problem = model.detailCutProblem { Text(problem).font(.caption).foregroundStyle(.red) }
            Spacer()
            if PageCut.hasBackup(cut.folder) {
                Button("처음 페이지로 되돌리기") { band = nil; model.restoreDetail() }.help("편집하기 전의 상세페이지로 돌아가요.")
            }
            Text("[완료]를 누르면 저장한 이미지에 반영돼요. 편집하기 전 파일은 결과 폴더의 '\(PageCut.backup)'에 남아요.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("취소") { band = nil; model.closeDetailCut() }
                Button("완료") { band = nil; model.saveDetailCut() }.disabled(!cut.isChanged || band != nil)
                if model.isSavingCut { ProgressView().controlSize(.small) }
            }
        }
        .disabled(model.isSavingCut)
    }
}
