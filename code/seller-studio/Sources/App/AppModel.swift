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

    /// 만들기 전에 사진에서 이물질과 워터마크를 지울지. 다음에 켤 때도 이어 쓴다.
    @Published var tidy = ImageEngine.isInstalled && UserDefaults.standard.object(forKey: "tidy") as? Bool ?? true { didSet { UserDefaults.standard.set(tidy, forKey: "tidy") } }
    /// 사진마다 지운 결과(열쇠는 사진의 digest)와, 지운 것 대신 원본을 쓰기로 한 사진.
    @Published private(set) var cleaned: [String: PhotoCleaner.Result] = [:]
    @Published private(set) var keepOriginal: Set<String> = []
    /// 만들기와 따로 지우는 중이면 그 진행 안내.
    @Published private(set) var cleaning: String?
    @Published private(set) var cleanProblem: String?

    @Published var voice = true
    /// 음성 안내에 쓸 목소리와 빠르기. 다음에 켤 때도 이어 쓴다.
    @Published var speaker = Voice.saved { didSet { speaker.save() } }
    @Published var music = true
    /// 이미지 장면을 동영상으로 움직이게 한다.
    @Published var motion = Motion.isInstalled
    /// 숏폼을 3~4분에 만든다. 새 비교, 구성안, 동영상, 다시 그리기를 건너뛴다. 다음에 켤 때도 이어 쓴다.
    @Published var fast = UserDefaults.standard.bool(forKey: "fast") { didSet { UserDefaults.standard.set(fast, forKey: "fast") } }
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

    // 제품 이미지 만들기. 필터와 장수는 다음에 켤 때도 이어 쓴다.
    let finder = ProductFinder()
    @Published var filters = Set((UserDefaults.standard.stringArray(forKey: "filters") ?? []).compactMap(ShootFilter.init)) { didSet { UserDefaults.standard.set(filters.map(\.rawValue), forKey: "filters") } }
    @Published var shootCount = min(Settings.shootMax, max(1, UserDefaults.standard.object(forKey: "shootCount") as? Int ?? 4)) { didSet { UserDefaults.standard.set(shootCount, forKey: "shootCount") } }
    @Published private(set) var shootPhase = Phase.idle
    @Published private(set) var shoot: PhotoShoot.Result?
    @Published private(set) var shootStart = Date()
    @Published private(set) var shootTook: TimeInterval?
    @Published private(set) var shootLog = WorkLog()
    @Published private(set) var shootSteps: [WorkLog.Step] = []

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
    /// 만드는 동안 단계마다 적는 기록과, 지금 보이는 결과를 만들 때의 기록.
    @Published private(set) var shortsLog = WorkLog()
    @Published private(set) var shortsSteps: [WorkLog.Step] = []
    @Published private(set) var detailLog = WorkLog()
    @Published private(set) var detailSteps: [WorkLog.Step] = []

    var isWorking: Bool { shortsPhase.isWorking || detailPhase.isWorking || shootPhase.isWorking }
    var isBusy: Bool { isWorking || cleaning != nil }

    private var shortsTask: Task<Void, Never>?
    private var detailTask: Task<Void, Never>?
    private var shootTask: Task<Void, Never>?
    private var referenceTask: Task<Void, Never>?
    private var cleanTask: Task<Void, Never>?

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

    // MARK: 이물질과 워터마크

    /// 결과물과 화면에 쓸 사진. 지운 것이 있으면 그것을 쓴다.
    func picture(_ photo: Photo) -> CGImage {
        tidy && !keepOriginal.contains(photo.digest) ? cleaned[photo.digest]?.image ?? photo.image : photo.image
    }

    /// 아직 살피지 않은 사진을 살펴 지운다. 판매자에게 알릴 말을 돌려준다. 지우지 못해도 원본으로 이어서 만든다.
    private func clean(_ photos: [Photo], step: @escaping @MainActor (String) -> Void) async throws -> [String] {
        guard tidy, ImageEngine.isInstalled else { return [] }
        cleanProblem = nil
        do {
            let results = try await PhotoCleaner.clean(photos: photos.map(\.image), keys: photos.map(\.digest)) { text in Task { @MainActor in step(text) } }
            for (photo, result) in zip(photos, results) { cleaned[photo.digest] = result }
            return cleanNotes(photos)
        } catch {
            try Task.checkCancellation()
            if error is CancellationError { throw error }
            cleanProblem = "사진에서 이물질을 지우지 못했어요. (\(error.localizedDescription))"
            return ["\(cleanProblem!) 원본 사진으로 만들었어요."]
        }
    }

    /// 지운 것을 알리는 말. 원본을 쓰기로 한 사진은 지웠다고 알리지 않는다.
    private func cleanNotes(_ photos: [Photo]) -> [String] {
        tidy ? PhotoCleaner.notes(photos.map { keepOriginal.contains($0.digest) ? .init() : cleaned[$0.digest] ?? .init() }) : []
    }

    func cleanNow() {
        guard !photos.isEmpty, !isBusy else { return }
        let photos = photos
        cleaning = "사진을 살펴보고 있어요"
        cleanTask = Task {
            _ = try? await clean(photos) { if self.cleaning != nil { self.cleaning = $0 } }
            cleaning = nil
        }
    }

    func cancelCleaning() { cleanTask?.cancel() }
    func toggleOriginal(_ photo: Photo) { keepOriginal.formSymmetricDifference([photo.digest]) }

    /// 저장한 결과를 지워 다음에 새로 살피게 한다.
    func forgetClean(_ photo: Photo) {
        CleanStore.remove(photo.digest)
        cleaned[photo.digest] = nil
        keepOriginal.remove(photo.digest)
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
    private func compare(_ photos: [Photo], _ info: ProductInfo, search: Bool = true, step: @escaping @MainActor (String) -> Void) async throws -> Prep {
        guard enhance else { return Prep(key: "") }
        let key = prepKey(photos, info), old = prep?.key == key ? prep : nil
        let result = try await Studio.compare(photos: photos.map(\.image), info: info, key: key, reuse: old, search: search) { text in Task { @MainActor in step(text) } }
        prep = result
        if result.outOfQuota, !ImageEngine.isInstalled { throw AppError("\(result.notes.last ?? "") \(Studio.photoOnly)") }
        return result
    }

    /// 문구를 쓰고 이미지를 정한다. 연출 이미지를 껐으면 등록한 사진을 쓴다. 비교(`comparing`)가 끝나기를 기다리는 동안 이미지를 미리 그린다. `notes`는 사진을 지운 일을 알리는 말.
    private func written<Copy: SellingCopy>(photos: [CGImage], info: ProductInfo, after comparing: Task<Prep, Error>, notes: [String], fast: Bool = false, step: @escaping @MainActor (String) -> Void,
                                            ready: @escaping @Sendable (Copy) async -> Void = { _ in }, write: @escaping @Sendable () async throws -> Copy, fallback: (Copy) -> [String: Asset]) async throws -> (Copy, [String: Asset]) {
        var copy: Copy, images: [String: Asset]
        if enhance {
            (copy, images) = try await Studio.create(info: info, photos: photos, fast: fast, step: { text in Task { @MainActor in step(text) } }, after: {
                // 취소하면 비교가 끝나기를 기다리지 않고 함께 멈춘다.
                _ = try await withTaskCancellationHandler { try await comparing.value } onCancel: { comparing.cancel() }
            }, ready: ready, write: write)
        } else {
            step("이 상품만의 디자인과 문구를 정하고 있어요")
            copy = try await WorkLog.step("디자인과 문구", write)
            step("문구가 사실과 맞는지 확인하고 있어요")
            copy = try await WorkLog.step("문구 사실 확인") { [copy] in try await copy.checked(info: info, photos: photos) }
            images = fallback(copy)
        }
        copy.checkItems = try await comparing.value.notes + notes + copy.checkItems
        return (copy, images)
    }

    private func prepKey(_ photos: [Photo], _ info: ProductInfo) -> String { photos.map(\.digest).joined() + "|" + info.name + "|" + info.features }

    /// 이 일에서 하는 단계를 모두 `log`에 적는다.
    private func logged(_ log: WorkLog, _ work: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        WorkLog.$current.withValue(log) { Task { await work() } }
    }

    func makeShorts(_ source: Source) {
        guard !photos.isEmpty, !isBusy else { return }
        let photos = photos, info = info, voice = voice ? speaker : nil, music = music, fast = fast, motion = motion && !fast, reference = reference
        shortsStart = Date()
        shortsLog = WorkLog()
        shortsPhase = .working("준비하고 있어요", nil)
        shortsTask = logged(shortsLog) { [self] in
            do {
                let step: @MainActor (String) -> Void = { if self.shortsPhase.isWorking { self.shortsPhase = .working($0, nil) } }
                @MainActor func real() -> [Asset] { photos.map { Asset(id: $0.id, image: picture($0), staged: false) } }
                var copy: ShortsCopy, images: [String: Asset], market = prep?.market
                switch source {
                case .ai:
                    // 참고영상은 비교하는 동안 함께 읽는다.
                    let shown = photos.map(\.image)
                    async let reading = reference.asyncMap { video in try await WorkLog.step("참고영상 구성 읽기") { try await ReferenceOutline.read(video, info: info, photos: shown) } }
                    // 비교하는 동안 사진을 함께 살핀다.
                    async let cleaning = clean(photos, step: step)
                    let comparing = Task { try await compare(photos, info, search: !fast, step: step) }
                    defer { comparing.cancel() }
                    let cleaned = try await cleaning
                    if reference != nil { step("참고영상의 장면과 구성을 읽고 있어요") }
                    let outline = try await reading
                    try Task.checkCancellation()
                    let pictures = photos.map(picture), recent = outline == nil ? DesignHistory.shorts.recent : []
                    let write: @Sendable () async throws -> ShortsCopy = { try await CopyWriter.shorts(photos: pictures, info: info, market: comparing.value.market, recent: recent, outline: outline, fast: fast) }
                    (copy, images) = try await written(photos: pictures, info: info, after: comparing, notes: cleaned, fast: fast, step: step, ready: { copy in if let voice { await copy.record(voice) } }, write: write) { Studio.fallback($0, photos: real()) }
                    market = try await comparing.value.market
                case .basic:
                    copy = CopyWriter.basicShorts(photos: photos.map(picture), info: info)
                    if reference != nil { copy.checkItems.insert("AI 없이 만들어서 참고영상의 구성은 따르지 못했어요.", at: 0) }
                    images = Studio.fallback(copy, photos: real())
                    copy.checkItems = cleanNotes(photos) + copy.checkItems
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
                shortsSteps = shortsLog.steps
                shortsPhase = .done
            } catch { shortsPhase = phase(after: error, hasResult: shortsFolder != nil) }
        }
    }

    func makeDetail(_ source: Source) {
        guard !photos.isEmpty, !isBusy else { return }
        let photos = photos, info = info, width = pageWidth
        detailStart = Date()
        detailLog = WorkLog()
        detailPhase = .working("준비하고 있어요", nil)
        detailTask = logged(detailLog) { [self] in
            do {
                let step: @MainActor (String) -> Void = { if self.detailPhase.isWorking { self.detailPhase = .working($0, nil) } }
                @MainActor func real() -> [Asset] { photos.map { Asset(id: $0.id, image: picture($0), staged: false) } }
                var copy: DetailCopy, images: [String: Asset], market = prep?.market
                switch source {
                case .ai:
                    // 비교하는 동안 사진을 함께 살핀다.
                    async let cleaning = clean(photos, step: step)
                    let comparing = Task { try await compare(photos, info, step: step) }
                    defer { comparing.cancel() }
                    let cleaned = try await cleaning
                    try Task.checkCancellation()
                    let pictures = photos.map(picture), recent = DesignHistory.detail.recent
                    let write: @Sendable () async throws -> DetailCopy = { try await CopyWriter.detail(photos: pictures, info: info, market: comparing.value.market, recent: recent) }
                    (copy, images) = try await written(photos: pictures, info: info, after: comparing, notes: cleaned, step: step, write: write) { Studio.fallback($0, photos: real()) }
                    market = try await comparing.value.market
                case .basic:
                    copy = CopyWriter.basicDetail(photos: photos.map(picture), info: info)
                    images = Studio.fallback(copy, photos: real())
                    copy.checkItems = cleanNotes(photos) + copy.checkItems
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
                detailSteps = detailLog.steps
                detailPhase = .done
            } catch { detailPhase = phase(after: error, hasResult: detailFolder != nil) }
        }
    }

    /// 올린 사진과 고른 필터로 새 제품 이미지를 만든다.
    func makeShoot() {
        guard !photos.isEmpty, !filters.isEmpty, !isBusy else { return }
        let photos = photos, info = info, filters = filters, count = shootCount
        shootStart = Date()
        shootLog = WorkLog()
        shootPhase = .working("준비하고 있어요", nil)
        shootTask = logged(shootLog) { [self] in
            do {
                let step: @MainActor (String) -> Void = { if self.shootPhase.isWorking { self.shootPhase = .working($0, nil) } }
                let cleaned = try await clean(photos, step: step)
                try Task.checkCancellation()
                var made = try await PhotoShoot.make(photos: photos.map(picture), info: info, filters: filters, count: count) { text in Task { @MainActor in step(text) } }
                made.notes = cleaned + made.notes
                shoot = made
                shootTook = Date().timeIntervalSince(shootStart)
                shootSteps = shootLog.steps
                shootPhase = .done
            } catch { shootPhase = phase(after: error, hasResult: shoot != nil) }
        }
    }

    /// 비교 결과를 지워서 다음에 새로 비교하게 한다.
    func resetPrep() {
        prep.map { MarketStore.remove($0.key) }
        prep = nil
    }

    func cancelShorts() { shortsTask?.cancel() }
    func cancelShoot() { shootTask?.cancel() }
    func cancelDetail() { detailTask?.cancel() }

    private func phase(after error: Error, hasResult: Bool) -> Phase {
        if error is CancellationError || Task.isCancelled { return hasResult ? .done : .idle }
        return .failed(error.localizedDescription, canLogin: (error as? Assistant.Exhausted)?.canLogin ?? false)
    }
}
