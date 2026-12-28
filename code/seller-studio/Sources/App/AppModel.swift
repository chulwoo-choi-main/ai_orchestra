import AppKit
import SwiftUI
import UniformTypeIdentifiers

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
    /// 음성 안내에 쓸 목소리와 빠르기. 다음에 켤 때도 이어 쓴다.
    @Published var speaker = Voice.saved { didSet { speaker.save() } }
    @Published var music = true
    /// 이미지 장면을 동영상으로 움직이게 한다.
    @Published var motion = Motion.isInstalled
    /// 숏폼에서 구성을 따라 만들 참고영상.
    @Published private(set) var reference: ReferenceVideo?
    @Published private(set) var isReadingReference = false
    @Published var shortsPhase = Phase.idle
    @Published var shortsCopy: ShortsCopy?
    @Published var shortsFolder: URL?

    @Published var pageWidth = Settings.detailWidth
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
    private var referenceTask: Task<Void, Never>?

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
            // 영상을 사진 칸에 놓아도 숏폼의 참고영상으로 받는다.
            if UTType(filenameExtension: url.pathExtension)?.conforms(to: .movie) == true { setReference(url); continue }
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

    // MARK: 참고영상

    func pickReference() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie]
        panel.message = "구성을 따라 할 영상을 하나 골라 주세요. \(Settings.referenceMaxSeconds)초까지 넣을 수 있어요."
        panel.prompt = "선택"
        if panel.runModal() == .OK, let url = panel.url { setReference(url) }
    }

    /// 장면이 바뀌는 곳을 찾아 둔다. 열 수 없으면 전에 넣은 영상을 그대로 둔다.
    func setReference(_ url: URL) {
        guard !isWorking else { return }
        referenceTask?.cancel()
        isReadingReference = true
        referenceTask = Task {
            do {
                let video = try await ReferenceVideo.load(url)
                guard !Task.isCancelled else { return }
                reference = video
            } catch {
                guard !Task.isCancelled else { return }
                notice = error.localizedDescription
            }
            isReadingReference = false
        }
    }

    func removeReference() {
        referenceTask?.cancel()
        isReadingReference = false
        reference = nil
    }

    // MARK: 만들기

    enum Source { case ai, basic, edited }

    /// 비교 결과는 두 탭이 함께 쓴다. 이미지는 문구가 정해진 뒤 설명에 맞춰 새로 만든다.
    private func compare(_ photos: [Photo], _ info: ProductInfo, step: @escaping @MainActor (String) -> Void) async throws -> Prep {
        guard enhance else { return Prep(key: "") }
        let key = prepKey(photos, info), old = prep?.key == key ? prep : nil
        let result = try await Studio.compare(photos: photos.map(\.image), info: info, key: key, reuse: old) { text in Task { @MainActor in step(text) } }
        prep = result
        if result.outOfQuota, !ImageEngine.isInstalled { throw AppError("\(result.notes.last ?? "") \(Studio.photoOnly)") }
        return result
    }

    /// 문구를 쓰고 이미지를 정한다. 연출 이미지를 껐으면 등록한 사진을 쓴다. `notes`는 비교할 때 빠진 것을 알리는 말.
    private func written<Copy: SellingCopy>(photos: [CGImage], info: ProductInfo, notes: [String], step: @escaping @MainActor (String) -> Void,
                                            write: @escaping @Sendable () async throws -> Copy, fallback: (Copy) -> [String: Asset]) async throws -> (Copy, [String: Asset]) {
        var copy: Copy, images: [String: Asset]
        if enhance {
            (copy, images) = try await Studio.create(info: info, photos: photos, step: { text in Task { @MainActor in step(text) } }, write: write)
        } else {
            step("이 상품만의 디자인과 문구를 정하고 있어요")
            copy = try await write()
            step("문구가 사실과 맞는지 확인하고 있어요")
            copy = try await copy.checked(info: info, photos: photos)
            images = fallback(copy)
        }
        copy.checkItems = notes + copy.checkItems
        return (copy, images)
    }

    private func prepKey(_ photos: [Photo], _ info: ProductInfo) -> String { photos.map(\.digest).joined() + "|" + info.name + "|" + info.features }

    func makeShorts(_ source: Source) {
        guard !photos.isEmpty, !isWorking else { return }
        let photos = photos, info = info, voice = voice ? speaker : nil, music = music, motion = motion, reference = reference
        shortsStart = Date()
        shortsPhase = .working("준비하고 있어요", nil)
        shortsTask = Task {
            do {
                let step: @MainActor (String) -> Void = { if self.shortsPhase.isWorking { self.shortsPhase = .working($0, nil) } }
                let real = photos.map { Asset(id: $0.id, image: $0.image, staged: false) }
                var copy: ShortsCopy, images: [String: Asset], market = prep?.market
                switch source {
                case .ai:
                    // 참고영상은 비교하는 동안 함께 읽는다.
                    let shown = photos.map(\.image)
                    async let reading = reference.asyncMap { try await ReferenceOutline.read($0, info: info, photos: shown) }
                    let ready = try await compare(photos, info, step: step)
                    market = ready.market
                    if reference != nil { step("참고영상의 장면과 구성을 읽고 있어요") }
                    let outline = try await reading
                    try Task.checkCancellation()
                    let pictures = photos.map(\.image), report = market, recent = outline == nil ? DesignHistory.shorts.recent : []
                    let write: @Sendable () async throws -> ShortsCopy = { try await CopyWriter.shorts(photos: pictures, info: info, market: report, recent: recent, outline: outline) }
                    (copy, images) = try await written(photos: pictures, info: info, notes: ready.notes, step: step, write: write) { Studio.fallback($0, photos: real) }
                case .basic:
                    copy = CopyWriter.basicShorts(photos: photos.map(\.image), info: info)
                    if reference != nil { copy.checkItems.insert("AI 없이 만들어서 참고영상의 구성은 따르지 못했어요.", at: 0) }
                    images = Studio.fallback(copy, photos: real)
                    market = nil
                case .edited:
                    guard let edited = shortsCopy else { throw CancellationError() }
                    copy = edited
                    images = shortsImages
                }
                try Task.checkCancellation()
                shortsPhase = voice != nil ? .working("광고 음성을 녹음하고 있어요", nil) : .working("영상을 만들고 있어요", 0)
                let used = images.filter { !excluded.contains($0.value.id) }
                let made = try await Maker.shorts(copy: copy, info: info, images: used, market: market, voice: voice, music: music, motion: motion && source != .basic,
                                                  step: { text in Task { @MainActor in step(text) } }) { value in
                    Task { @MainActor in
                        if self.shortsPhase.isWorking { self.shortsPhase = .working("영상을 만들고 있어요", value) }
                    }
                }
                copy.checkItems = made.notes + copy.checkItems.filter { !$0.hasPrefix(Motion.mark) }
                shortsCopy = copy
                shortsImages = images
                shortsNotice = made.notice
                if source == .ai, !copy.follows { DesignHistory.shorts.add(copy.signature) }
                shortsFolder = made.folder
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
                    market = ready.market
                    try Task.checkCancellation()
                    let pictures = photos.map(\.image), report = market, recent = DesignHistory.detail.recent
                    let write: @Sendable () async throws -> DetailCopy = { try await CopyWriter.detail(photos: pictures, info: info, market: report, recent: recent) }
                    (copy, images) = try await written(photos: pictures, info: info, notes: ready.notes, step: step, write: write) { Studio.fallback($0, photos: real) }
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
    func resetPrep() {
        prep.map { MarketStore.remove($0.key) }
        prep = nil
    }

    func cancelShorts() { shortsTask?.cancel() }
    func cancelDetail() { detailTask?.cancel() }

    private func phase(after error: Error, hasResult: Bool) -> Phase {
        if error is CancellationError || Task.isCancelled { return hasResult ? .done : .idle }
        return .failed(error.localizedDescription, canLogin: (error as? Assistant.Exhausted)?.canLogin ?? false)
    }
}
