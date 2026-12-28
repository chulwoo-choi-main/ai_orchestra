import AppKit
import SwiftUI

enum Phase: Equatable {
    case idle
    case working(String, Double?)
    case done
    /// 실패한 까닭. `canLogin`이면 클로드에 로그인해 이어 갈 수 있다.
    case failed(String, canLogin: Bool)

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

    /// 비교와 연출 이미지를 쓸지. 비교 결과는 두 탭이 함께 쓴다.
    @Published var enhance = true
    @Published var prep: Prep?
    @Published var excluded: Set<UUID> = []
    /// 숏폼 장면마다 새로 만든 이미지.
    @Published private(set) var shortsImages: [String: Asset] = [:]
    /// 지금 보이는 영상을 만들 때의 AI 안내 문구
    @Published private(set) var shortsNotice = ""
    var shortsShots: [Asset] { (shortsCopy?.shots ?? []).compactMap { shortsImages[$0.key] }.filter(\.staged) }
    /// 상세페이지 구역마다 새로 만든 이미지.
    @Published private(set) var detailImages: [String: Asset] = [:]
    var detailShots: [Asset] { (detailCopy?.shots ?? []).compactMap { detailImages[$0.key] }.filter(\.staged) }

    /// 만들기 시작한 때와, 지금 보이는 결과를 만드는 데 걸린 시간(초)
    @Published private(set) var shortsStart = Date()
    @Published private(set) var shortsTook: TimeInterval?
    @Published private(set) var detailStart = Date()
    @Published private(set) var detailTook: TimeInterval?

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

    /// 비교 결과는 두 탭이 함께 쓴다. 이미지는 문구가 정해진 뒤 설명에 맞춰 새로 만든다.
    private func compare(_ photos: [Photo], _ info: ProductInfo, step: @escaping @MainActor (String) -> Void) async throws -> Prep {
        guard enhance else { return Prep(key: "") }
        let key = prepKey(photos, info), old = prep?.key == key ? prep : nil
        let result = try await Studio.compare(photos: photos.map(\.image), info: info, key: key, reuse: old) { text in Task { @MainActor in step(text) } }
        prep = result
        return result
    }

    private func prepKey(_ photos: [Photo], _ info: ProductInfo) -> String { photos.map(\.digest).joined() + "|" + info.name + "|" + info.features }

    func makeShorts(_ source: Source) {
        guard !photos.isEmpty, !isWorking else { return }
        let photos = photos, info = info, voice = voice, music = music
        shortsStart = Date()
        shortsPhase = .working("준비하고 있어요", nil)
        shortsTask = Task {
            do {
                let step: @MainActor (String) -> Void = { if self.shortsPhase.isWorking { self.shortsPhase = .working($0, nil) } }
                let real = photos.map { Asset(id: $0.id, image: $0.image, staged: false) }
                var copy: ShortsCopy, images: [String: Asset], market = prep?.market
                switch source {
                case .ai:
                    let ready = try await compare(photos, info, step: step)
                    if ready.outOfQuota, enhance, !ImageEngine.isInstalled { throw AppError("\(ready.notes.last ?? "") \(Studio.photoOnly)") }
                    market = ready.market
                    try Task.checkCancellation()
                    let pictures = photos.map(\.image), report = market, recent = DesignHistory.shorts.recent
                    let write: @Sendable () async throws -> ShortsCopy = { try await CopyWriter.shorts(photos: pictures, info: info, market: report, recent: recent) }
                    if enhance {
                        (copy, images) = try await Studio.create(info: info, photos: pictures, step: { text in Task { @MainActor in step(text) } }, write: write)
                    } else {
                        step("이 상품만의 디자인과 문구를 정하고 있어요")
                        copy = try await write()
                        step("문구가 사실과 맞는지 확인하고 있어요")
                        copy = try await copy.checked(info: info, photos: pictures)
                        images = Studio.fallback(copy, photos: real)
                    }
                    copy.checkItems = ready.notes + copy.checkItems
                case .basic:
                    copy = CopyWriter.basicShorts(photos: photos.map(\.image), info: info)
                    images = Studio.fallback(copy, photos: real)
                    market = nil
                case .edited:
                    guard let edited = shortsCopy else { throw CancellationError() }
                    copy = edited
                    images = shortsImages
                }
                try Task.checkCancellation()
                shortsPhase = voice ? .working("광고 음성을 녹음하고 있어요", nil) : .working("영상을 만들고 있어요", 0)
                let used = images.filter { !excluded.contains($0.value.id) }
                let folder = try await Maker.shorts(copy: copy, info: info, images: used, market: market, voice: voice, music: music) { value in
                    Task { @MainActor in
                        if self.shortsPhase.isWorking { self.shortsPhase = .working("영상을 만들고 있어요", value) }
                    }
                }
                shortsCopy = copy
                shortsImages = images
                shortsNotice = Maker.notice(copy, images: used, voice: voice)
                if source == .ai { DesignHistory.shorts.add(copy.signature) }
                shortsFolder = folder
                shortsTook = Date().timeIntervalSince(shortsStart)
                shortsPhase = .done
            } catch { shortsPhase = phase(after: error, hasResult: shortsFolder != nil) }
        }
    }

    func makeDetail(_ source: Source) {
        guard !photos.isEmpty, !isWorking else { return }
        let photos = photos, info = info, width = pageWidth
        detailStart = Date()
        detailPhase = .working("준비하고 있어요", nil)
        detailTask = Task {
            do {
                let step: @MainActor (String) -> Void = { if self.detailPhase.isWorking { self.detailPhase = .working($0, nil) } }
                let real = photos.map { Asset(id: $0.id, image: $0.image, staged: false) }
                var copy: DetailCopy, images: [String: Asset], market = prep?.market
                switch source {
                case .ai:
                    let ready = try await compare(photos, info, step: step)
                    if ready.outOfQuota, enhance, !ImageEngine.isInstalled { throw AppError("\(ready.notes.last ?? "") \(Studio.photoOnly)") }
                    market = ready.market
                    try Task.checkCancellation()
                    let pictures = photos.map(\.image), report = market, recent = DesignHistory.detail.recent
                    let write: @Sendable () async throws -> DetailCopy = { try await CopyWriter.detail(photos: pictures, info: info, market: report, recent: recent) }
                    if enhance {
                        (copy, images) = try await Studio.create(info: info, photos: pictures, step: { text in Task { @MainActor in step(text) } }, write: write)
                    } else {
                        step("이 상품만의 디자인과 문구를 정하고 있어요")
                        copy = try await write()
                        step("문구가 사실과 맞는지 확인하고 있어요")
                        copy = try await copy.checked(info: info, photos: pictures)
                        images = Studio.fallback(copy, photos: real)
                    }
                    copy.checkItems = ready.notes + copy.checkItems
                case .basic:
                    copy = CopyWriter.basicDetail(photos: photos.map(\.image), info: info)
                    images = Studio.fallback(copy, photos: real)
                    market = nil
                case .edited:
                    guard let edited = detailCopy else { throw CancellationError() }
                    copy = edited
                    images = detailImages
                }
                try Task.checkCancellation()
                detailPhase = .working("상세페이지를 만들고 있어요", nil)
                let folder = try await Maker.detail(copy: copy, info: info, images: images.filter { !excluded.contains($0.value.id) }, market: market, width: width)
                if source == .ai { DesignHistory.detail.add(copy.signature) }
                detailCopy = copy
                detailImages = images
                detailFolder = folder
                detailTook = Date().timeIntervalSince(detailStart)
                detailPhase = .done
            } catch { detailPhase = phase(after: error, hasResult: detailFolder != nil) }
        }
    }

    /// 비교 결과를 지워서 다음에 새로 비교하게 한다.
    func resetPrep() { prep = nil }

    func cancelShorts() { shortsTask?.cancel() }
    func cancelDetail() { detailTask?.cancel() }

    private func phase(after error: Error, hasResult: Bool) -> Phase {
        if error is CancellationError || Task.isCancelled { return hasResult ? .done : .idle }
        return .failed(error.localizedDescription, canLogin: (error as? Assistant.Exhausted)?.canLogin ?? false)
    }
}
