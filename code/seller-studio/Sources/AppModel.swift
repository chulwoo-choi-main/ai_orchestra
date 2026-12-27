import AppKit
import SwiftUI

enum Phase: Equatable {
    case idle
    case working(String, Double?)
    case done
    case failed(String)

    var isWorking: Bool { if case .working = self { true } else { false } }
}

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    @Published var photos: [Photo] = []
    @Published var info = ProductInfo()
    @Published var notice: String?

    @Published var voice = true
    @Published var music = true
    @Published var shortsPhase = Phase.idle
    @Published var shortsCopy: ShortsCopy?
    @Published var shortsFolder: URL?

    @Published var pageWidth = 860
    @Published var detailPhase = Phase.idle
    @Published var detailCopy: DetailCopy?
    @Published var detailFolder: URL?

    /// 비교와 연출 이미지를 쓸지. 결과는 두 탭이 함께 쓴다.
    @Published var enhance = true
    @Published var prep: Prep?
    @Published var excluded: Set<UUID> = []
    /// 결과를 만들 때 쓴 이미지. 문구만 고쳐 다시 만들 때 번호가 어긋나지 않게 보관한다.
    private var shortsAssets: [Asset] = []
    private var detailAssets: [Asset] = []

    var isWorking: Bool { shortsPhase.isWorking || detailPhase.isWorking }

    private var shortsTask: Task<Void, Never>?
    private var detailTask: Task<Void, Never>?

    // MARK: 사진

    func pickPhotos() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        panel.message = "상품 사진을 골라 주세요. 여러 장을 한꺼번에 고를 수 있어요."
        panel.prompt = "추가"
        if panel.runModal() == .OK { add(panel.urls) }
    }

    func add(_ urls: [URL]) {
        var broken = 0, same = 0, over = 0
        for url in urls {
            guard photos.count < Photo.maxCount else { over += 1; continue }
            guard let photo = Photo.load(url) else { broken += 1; continue }
            if photos.contains(where: { $0.digest == photo.digest }) { same += 1; continue }
            photos.append(photo)
        }
        var lines: [String] = []
        if broken > 0 { lines.append("사진이 아니거나 열 수 없는 파일 \(broken)개를 뺐어요.") }
        if same > 0 { lines.append("이미 추가한 사진 \(same)장을 뺐어요.") }
        if over > 0 { lines.append("사진은 \(Photo.maxCount)장까지 넣을 수 있어서 \(over)장을 뺐어요.") }
        notice = lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    func remove(_ photo: Photo) { photos.removeAll { $0.id == photo.id } }

    func move(_ id: UUID, to index: Int) {
        guard let from = photos.firstIndex(where: { $0.id == id }), photos.indices.contains(index), from != index else { return }
        photos.insert(photos.remove(at: from), at: index)
    }

    // MARK: 만들기

    enum Source { case ai, basic, edited }

    /// 비교와 연출 이미지를 준비한다. 사진과 상품 정보가 그대로면 전에 만든 것을 쓴다.
    private func prepare(_ photos: [Photo], _ info: ProductInfo, step: @escaping @MainActor (String) -> Void) async throws -> Prep {
        guard enhance else { return Prep(key: "") }
        let key = photos.map(\.digest).joined() + "|" + info.name + "|" + info.features
        let old = prep?.key == key ? prep : nil
        if let old, old.market != nil, !old.staged.isEmpty { return old }
        let result = try await Studio.prepare(photos: photos.map(\.image), info: info, key: key, reuse: old) { text in
            Task { @MainActor in step(text) }
        }
        prep = result
        return result
    }

    private func usable(_ assets: [Asset]) -> [Asset] { assets.filter { !excluded.contains($0.id) } }

    /// 뺀 이미지를 가리키던 번호를 남은 이미지 번호로 바꾼다.
    private func renumber(_ number: Int, in assets: [Asset]) -> Int {
        let kept = usable(assets)
        guard assets.indices.contains(number - 1), let index = kept.firstIndex(where: { $0.id == assets[number - 1].id }) else { return 1 }
        return index + 1
    }

    func makeShorts(_ source: Source) {
        guard !photos.isEmpty, !isWorking else { return }
        let photos = photos, info = info, voice = voice, music = music
        shortsPhase = .working("준비하고 있어요", nil)
        shortsTask = Task {
            do {
                var copy: ShortsCopy, assets = photos.map { Asset(id: $0.id, image: $0.image, staged: false) }, market = prep?.market
                switch source {
                case .ai:
                    let ready = try await prepare(photos, info) { if self.shortsPhase.isWorking { self.shortsPhase = .working($0, nil) } }
                    assets = usable(assets + ready.staged)
                    market = ready.market
                    try Task.checkCancellation()
                    shortsPhase = .working("팔리는 문구를 쓰고 있어요", nil)
                    copy = try await CopyWriter.shorts(assets: assets, info: info, market: market)
                    copy.checkItems = ready.notes + copy.checkItems
                case .basic:
                    copy = CopyWriter.basicShorts(photos: assets.map(\.image), info: info)
                    market = nil
                case .edited:
                    guard let edited = shortsCopy else { throw CancellationError() }
                    copy = edited
                    for i in copy.scenes.indices { copy.scenes[i].photo = renumber(copy.scenes[i].photo, in: shortsAssets) }
                    assets = usable(shortsAssets)
                }
                try Task.checkCancellation()
                shortsPhase = voice ? .working("광고 음성을 녹음하고 있어요", nil) : .working("영상을 만들고 있어요", 0)
                let folder = try await Maker.shorts(copy: copy, info: info, assets: assets, market: market, voice: voice, music: music) { value in
                    Task { @MainActor in
                        if self.shortsPhase.isWorking { self.shortsPhase = .working("영상을 만들고 있어요", value) }
                    }
                }
                shortsCopy = copy
                shortsAssets = assets
                shortsFolder = folder
                shortsPhase = .done
            } catch { shortsPhase = phase(after: error, hasResult: shortsFolder != nil) }
        }
    }

    func makeDetail(_ source: Source) {
        guard !photos.isEmpty, !isWorking else { return }
        let photos = photos, info = info, width = pageWidth
        detailPhase = .working("준비하고 있어요", nil)
        detailTask = Task {
            do {
                var copy: DetailCopy, assets = photos.map { Asset(id: $0.id, image: $0.image, staged: false) }, market = prep?.market
                switch source {
                case .ai:
                    let ready = try await prepare(photos, info) { if self.detailPhase.isWorking { self.detailPhase = .working($0, nil) } }
                    assets = usable(assets + ready.staged)
                    market = ready.market
                    try Task.checkCancellation()
                    detailPhase = .working("팔리는 문구를 쓰고 있어요", nil)
                    copy = try await CopyWriter.detail(assets: assets, info: info, market: market)
                    copy.checkItems = ready.notes + copy.checkItems
                case .basic:
                    copy = CopyWriter.basicDetail(photos: assets.map(\.image), info: info)
                    market = nil
                case .edited:
                    guard let edited = detailCopy else { throw CancellationError() }
                    copy = edited
                    for i in copy.points.indices { copy.points[i].photo = renumber(copy.points[i].photo, in: detailAssets) }
                    assets = usable(detailAssets)
                }
                try Task.checkCancellation()
                detailPhase = .working("상세페이지를 만들고 있어요", nil)
                let folder = try await Maker.detail(copy: copy, info: info, assets: assets, market: market, width: width)
                detailCopy = copy
                detailAssets = assets
                detailFolder = folder
                detailPhase = .done
            } catch { detailPhase = phase(after: error, hasResult: detailFolder != nil) }
        }
    }

    /// 비교와 연출 이미지를 지워서 다음에 새로 만들게 한다.
    func resetPrep() { prep = nil; excluded = [] }

    func cancelShorts() { shortsTask?.cancel() }
    func cancelDetail() { detailTask?.cancel() }

    private func phase(after error: Error, hasResult: Bool) -> Phase {
        if error is CancellationError || Task.isCancelled { return hasResult ? .done : .idle }
        return .failed(error.localizedDescription)
    }
}
