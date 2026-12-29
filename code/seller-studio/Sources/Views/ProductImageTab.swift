import AppKit
import SwiftUI

/// 상품 찾기 → 사진 올리기 → 필터 고르기 → 만든 이미지 내려받기를 위에서 아래로 따라간다.
struct ProductImageTab: View {
    @ObservedObject var model: AppModel
    @ObservedObject var finder: ProductFinder
    @State private var large: ShootImage?
    @State private var targeted = false

    var body: some View {
        ScrollViewReader { page in
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    search
                    upload
                    filter(page)
                    results.id("results")
                }
                // 글 칸의 파란 테두리가 잘리지 않게 한다.
                .padding(.horizontal, 4).padding(.top, 4).padding(.bottom, 20)
            }
            // 다 만들면 결과가 바로 보이게 한다.
            .onChange(of: model.shootPhase) { old, new in if old.isWorking, !new.isWorking { withAnimation { page.scrollTo("results", anchor: .top) } } }
        }
        .sheet(item: $large) { LargeImage(image: $0, name: title) }
    }

    private var title: String { model.info.name.trimmed.isEmpty ? "제품 이미지" : model.info.name.trimmed }

    private func heading(_ text: String, _ hint: String = "") -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(text).font(.title3.bold())
            Text(hint).font(.callout).foregroundStyle(.secondary)
        }
    }

    // MARK: 1. 상품 찾기

    private var search: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("1. 판매 중인 상품 찾기", "사진이 이미 있으면 건너뛰어도 돼요")
            HStack {
                TextField("상품명", text: $model.info.name, prompt: Text("예: 라탄 무드등")).textFieldStyle(.roundedBorder).labelsHidden().onSubmit(find)
                Button("상품 찾기", action: find).disabled(model.info.name.trimmed.isEmpty || finder.isWorking)
            }
            switch finder.state {
            case .idle: EmptyView()
            case .working(let text): WorkingRow(text: text, start: finder.start, cancel: finder.cancel)
            case .failed(let reason): Label(reason, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            case .done: found
            }
        }
    }

    private func find() { finder.find(model.info.name) }

    @ViewBuilder private var found: some View {
        let result = finder.result
        if !result.products.isEmpty {
            Text("'\(finder.word)' 상품 \(result.products.count)개를 찾았어요. 누르면 상품 페이지의 이미지를 볼 수 있어요.").font(.callout).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170, maximum: 240), spacing: 12)], alignment: .leading, spacing: 12) {
                ForEach(result.products) { product in
                    ProductCard(product: product, isChosen: finder.chosen?.id == product.id) { finder.choose(product) }
                }
            }
        }
        if let chosen = finder.chosen { gallery(chosen) }
        if !result.linkOnly.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("링크만 볼 수 있는 상품").font(.callout.bold())
                Text("쇼핑몰이 이미지를 가져가지 못하게 막은 곳이에요. 링크를 열어 직접 저장한 뒤 아래에 올려 주세요.").font(.caption).foregroundStyle(.secondary)
                ForEach(result.linkOnly) { product in
                    HStack {
                        Text(product.name).lineLimit(1)
                        Text(product.market).foregroundStyle(.secondary).lineLimit(1)
                        Spacer()
                        Link("링크 열기", destination: product.url)
                    }
                    .font(.callout)
                }
            }
        }
    }

    private func gallery(_ product: FoundProduct) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if finder.isLoading {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text("상품 페이지의 이미지를 가져오고 있어요") }
            } else {
                SaveBar(title: "\(product.name) 이미지 \(finder.images.count)장", name: product.name, files: finder.images.map { image in { image.file } })
                    .id(product.id)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120, maximum: 170), spacing: 10)], alignment: .leading, spacing: 12) {
                    ForEach(finder.images) { image in
                        VStack(spacing: 6) {
                            Tile(image: image.preview, fill: false)
                            Text("\(image.width) x \(image.height)").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                            SaveButton(name: product.name) { image.file }
                        }
                    }
                }
                Text("다른 판매자가 찍은 사진일 수 있어요. 쓸 권리가 있는 사진만 써 주세요.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
    }

    // MARK: 2. 사진 올리기

    private var upload: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("2. 제품 사진 올리기", "왼쪽 '상품 사진'과 같은 사진이에요")
            HStack(spacing: 10) {
                ForEach(model.photos) { photo in
                    Tile(image: model.picture(photo)).frame(width: 64)
                        .overlay(alignment: .topTrailing) {
                            Button { model.remove(photo) } label: {
                                Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(.white, .black.opacity(0.7))
                            }
                            .buttonStyle(.plain).padding(3).accessibilityLabel("사진 삭제").help("삭제")
                        }
                }
                if model.photos.isEmpty { Text("사진을 여기에 끌어다 놓거나 버튼을 눌러 주세요.").foregroundStyle(.secondary) }
                Spacer(minLength: 0)
                Button("사진 올리기", systemImage: "plus", action: model.pickPhotos).disabled(model.photos.count >= Photo.maxCount).fixedSize()
            }
            .padding(12).frame(minHeight: 88)
            .background(RoundedRectangle(cornerRadius: 8).fill(targeted ? Color.accentColor.opacity(0.12) : .clear))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.secondary.opacity(0.5), style: .init(lineWidth: 1, dash: [5])))
            .dropDestination(for: URL.self) { urls, _ in model.add(urls); return true } isTargeted: { targeted = $0 }
        }
    }

    // MARK: 3. 필터

    private func filter(_ page: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                heading("3. 필터 고르기", "묶음마다 여러 개를 고르면 섞어서 만들어요")
                Spacer()
                if !model.filters.isEmpty { Button("모두 끄기") { model.filters = [] }.controlSize(.small) }
            }
            Grid(alignment: .topLeading, horizontalSpacing: 12, verticalSpacing: 12) {
                ForEach(ShootFilter.groups, id: \.name) { group in
                    GridRow {
                        Text(group.name).font(.callout).foregroundStyle(.secondary).padding(.top, 7).gridColumnAlignment(.leading).fixedSize()
                        Flow(spacing: 8) { ForEach(group.filters, content: chip) }
                    }
                }
            }
            HStack(spacing: 14) {
                Stepper("장수 \(model.shootCount)장", value: $model.shootCount, in: 1...Settings.shootMax).monospacedDigit().fixedSize()
                Text("\(max(1, (20 + model.shootCount * 32) / 60))~\((80 + model.shootCount * 40) / 60)분 걸려요").font(.callout).foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                if let missing { Text(missing).font(.callout).foregroundStyle(.secondary) }
                Button("제품 이미지 만들기") {
                    model.makeShoot()
                    withAnimation { page.scrollTo("results", anchor: .bottom) }
                }
                .buttonStyle(.borderedProminent).controlSize(.large).disabled(missing != nil)
            }
            if ShootFilter.needed(model.filters) > model.shootCount {
                Text("고른 필터가 장수보다 많아서 일부는 빠져요. 모두 쓰려면 \(ShootFilter.needed(model.filters))장이 필요해요.\(ShootFilter.needed(model.filters) > Settings.shootMax ? " 한 번에 \(Settings.shootMax)장까지 만들 수 있으니 나눠서 만들어 주세요." : "")")
                    .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// 만들 수 없는 까닭.
    private var missing: String? {
        if model.photos.isEmpty { return "제품 사진을 먼저 올려 주세요" }
        if model.filters.isEmpty { return "필터를 하나 이상 골라 주세요" }
        if model.shootPhase.isWorking { return "만들고 있어요" }
        return model.isBusy ? "다른 작업이 끝나면 만들 수 있어요" : nil
    }

    private func chip(_ filter: ShootFilter) -> some View {
        let isOn = model.filters.contains(filter)
        return Button { model.filters.formSymmetricDifference([filter]) } label: {
            HStack(spacing: 4) {
                if isOn { Image(systemName: "checkmark").font(.caption.bold()) }
                Text(filter.rawValue)
            }
            .padding(.horizontal, 13).padding(.vertical, 6)
            .background(Capsule().fill(isOn ? Color.accentColor.opacity(0.2) : .clear))
            .overlay(Capsule().strokeBorder(isOn ? Color.accentColor : Color.secondary.opacity(0.45)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain).accessibilityAddTraits(isOn ? .isSelected : [])
    }

    // MARK: 4. 만든 이미지

    @ViewBuilder private var results: some View {
        switch model.shootPhase {
        case .idle: EmptyView()
        case .working(let text, _): WorkingRow(text: text, start: model.shootStart, log: model.shootLog, cancel: model.cancelShoot)
        case .failed(let reason, let canLogin):
            VStack(alignment: .leading, spacing: 10) {
                Label(reason, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                HStack {
                    if canLogin { Button("클로드 로그인", action: Assistant.openLogin) }
                    Button("다시 시도", action: model.makeShoot).disabled(missing != nil)
                }
                LiveSteps(log: model.shootLog)
            }
        case .done:
            if let shoot = model.shoot {
                VStack(alignment: .leading, spacing: 12) {
                    heading("4. 만든 이미지", model.shootTook.map { "걸린 시간 \(clock(max(1, $0)))" } ?? "")
                    SaveBar(title: "\(shoot.images.count)장", name: title, files: shoot.images.map { one in { one.file } }).id(shoot.folder)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 190, maximum: 260), spacing: 12)], alignment: .leading, spacing: 16) {
                        ForEach(shoot.images) { one in
                            VStack(spacing: 8) {
                                Button { large = one } label: { Tile(image: one.image) }.buttonStyle(.plain).accessibilityLabel("\(one.name) 이미지 크게 보기").help("크게 보기")
                                HStack {
                                    Text(one.name).font(.callout)
                                    Spacer()
                                    SaveButton(name: title) { one.file }
                                }
                            }
                        }
                    }
                    StepSummary(steps: model.shootSteps)
                    CheckList(items: shoot.notes + ["AI로 만든 이미지예요. 실제 상품과 색, 모양, 글자가 같은지 확인해 주세요."])
                }
            }
        }
    }
}

// MARK: - 부품

/// 한 줄에 다 들어가지 않으면 다음 줄로 넘긴다.
private struct Flow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let places = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: places.map(\.maxX).max() ?? 0, height: places.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, place) in zip(subviews, arrange(subviews, width: bounds.width)) {
            view.place(at: CGPoint(x: bounds.minX + place.minX, y: bounds.minY + place.minY), proposal: ProposedViewSize(place.size))
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        var x: CGFloat = 0, y: CGFloat = 0, tall: CGFloat = 0
        return subviews.map { view in
            let size = view.sizeThatFits(.unspecified)
            // 소수점 차이로 줄이 바뀌지 않게 조금 여유를 둔다.
            if x > 0, x + size.width > width + 0.5 { (x, y, tall) = (0, y + tall + spacing, 0) }
            defer { x += size.width + spacing; tall = max(tall, size.height) }
            return CGRect(origin: CGPoint(x: x, y: y), size: size)
        }
    }
}

private struct WorkingRow: View {
    let text: String, start: Date
    var log: WorkLog?
    let cancel: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            ProgressView().controlSize(.small)
            VStack(alignment: .leading, spacing: 3) {
                Text(text).monospacedDigit()
                TimelineView(.periodic(from: start, by: 1)) { now in
                    Text("걸린 시간 \(clock(now.date.timeIntervalSince(start)))").font(.callout).monospacedDigit().foregroundStyle(.secondary)
                }
                if let log { LiveSteps(log: log).padding(.top, 6) }
            }
            Spacer()
            Button("취소", action: cancel)
        }
        .padding(14).background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
    }
}

/// 정사각형 칸에 담은 그림. `fill`이 아니면 잘리는 곳 없이 모두 보여 준다.
private struct Tile: View {
    let image: CGImage
    var fill = true
    var body: some View {
        Color.secondary.opacity(0.1).aspectRatio(1, contentMode: .fit)
            .overlay { Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: fill ? .fill : .fit) }
            .clipShape(RoundedRectangle(cornerRadius: 6)).contentShape(Rectangle())
    }
}

private struct ProductCard: View {
    let product: FoundProduct, isChosen: Bool, choose: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(action: choose) {
                VStack(alignment: .leading, spacing: 6) {
                    if let cover = product.cover { Tile(image: cover.preview) }
                    Text(product.name).font(.callout).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
                    Text(product.price).font(.callout.bold()).foregroundStyle(product.price.contains("원") ? .primary : .secondary).lineLimit(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityAddTraits(isChosen ? .isSelected : []).help("이미지 보기")
            HStack {
                Text(product.market).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 4)
                Link("링크 열기", destination: product.url).font(.caption).help(product.url.absoluteString).fixedSize()
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(isChosen ? Color.accentColor.opacity(0.12) : .clear))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(isChosen ? Color.accentColor : Color.secondary.opacity(0.25)))
    }
}

/// 다운로드 폴더에 저장한다. 처음에는 맥이 폴더를 써도 되는지 물어볼 수 있어 화면을 멈추지 않고 저장한다.
@MainActor private func save(_ files: [@Sendable () -> (data: Data, ext: String)?], name: String) async throws -> [URL] {
    try await Task.detached {
        let ready = files.compactMap { $0() }
        guard ready.count == files.count else { throw AppError("이미지를 파일로 바꾸지 못했어요.") }
        return try Downloads.save(ready, name: name)
    }.value
}

private struct SaveButton: View {
    let name: String, file: @Sendable () -> (data: Data, ext: String)?
    @State private var saved: URL?
    @State private var problem: String?
    var body: some View {
        Button(saved == nil ? "다운로드" : "저장했어요", systemImage: saved == nil ? "arrow.down.to.line" : "checkmark") {
            // 저장한 뒤에 누르면 파일이 있는 곳을 보여 준다.
            if let saved, FileManager.default.fileExists(atPath: saved.path) { NSWorkspace.shared.activateFileViewerSelecting([saved]); return }
            Task { do { saved = try await save([file], name: name).first } catch { problem = error.localizedDescription } }
        }
        .controlSize(.small).help(saved.map { "다운로드 폴더의 \($0.lastPathComponent) 보기" } ?? "다운로드 폴더에 저장")
        .alert("저장하지 못했어요", isPresented: .init(get: { problem != nil }, set: { if !$0 { problem = nil } })) { Button("확인") {} } message: { Text(problem ?? "") }
    }
}

private struct SaveBar: View {
    let title: String, name: String, files: [@Sendable () -> (data: Data, ext: String)?]
    @State private var saved: [URL] = []
    @State private var isSaving = false
    @State private var problem: String?
    var body: some View {
        HStack(spacing: 10) {
            Text(title).font(.headline).lineLimit(1)
            Spacer()
            if let problem { Text(problem).font(.callout).foregroundStyle(.orange) }
            if !saved.isEmpty {
                Text("다운로드 폴더에 \(saved.count)장 저장했어요").font(.callout).foregroundStyle(.secondary)
                Button("폴더 열기") { NSWorkspace.shared.activateFileViewerSelecting(saved) }
            }
            Button("모두 다운로드", systemImage: "arrow.down.to.line") {
                isSaving = true
                Task {
                    do { (saved, problem) = (try await save(files, name: name), nil) } catch { problem = error.localizedDescription }
                    isSaving = false
                }
            }
            .disabled(files.isEmpty || isSaving)
        }
    }
}

private struct LargeImage: View {
    let image: ShootImage, name: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 14) {
            Image(decorative: image.image, scale: 1).resizable().scaledToFit().frame(width: 620, height: 620).clipShape(RoundedRectangle(cornerRadius: 6))
            HStack {
                Text(image.name).font(.headline)
                Spacer()
                SaveButton(name: name) { image.file }.controlSize(.regular)
                Button("닫기") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
    }
}
