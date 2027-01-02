import Combine
import SwiftUI

/// 화면이 보여 주는 모든 상태. 하는 일은 기능별 파일(`PhotoActions`, `MakeShorts` 등)에 있다.
@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    // MARK: 사진과 상품 정보

    @Published var photos: [Photo] = []
    @Published var info = ProductInfo()
    @Published var notice: String?
    private var saving: AnyCancellable?

    /// 지난번에 넣은 사진과 상품 정보를 불러오고, 그 뒤로 바뀔 때마다 저장한다.
    func openDraft() {
        if let draft = DraftStore.load() { (photos, info) = (draft.photos, draft.info) }
        saving = $photos.combineLatest($info).dropFirst().debounce(for: .seconds(0.5), scheduler: DispatchQueue.main).sink { DraftStore.save($0, $1) }
    }

    /// 다른 상품을 만들 수 있게 사진과 상품 정보를 비운다. 만든 결과는 남는다.
    func clearDraft() { (photos, info) = ([], ProductInfo()) }

    /// 만들기 전에 사진에서 이물질과 워터마크를 지울지. 다음에 켤 때도 이어 쓴다.
    @Published var tidy = ImageEngine.isInstalled && UserDefaults.standard.object(forKey: "tidy") as? Bool ?? true { didSet { UserDefaults.standard.set(tidy, forKey: "tidy") } }
    /// 사진마다 지운 결과(열쇠는 사진의 digest)와, 지운 것 대신 원본을 쓰기로 한 사진.
    @Published var cleaned: [String: PhotoCleaner.Result] = [:]
    @Published var keepOriginal: Set<String> = []
    /// 만들기와 따로 지우는 중이면 그 진행 안내.
    @Published var cleaning: String?
    @Published var cleanProblem: String?
    var cleanTask: Task<Void, Never>?

    /// 모델을 새로 설치했으면 앱을 다시 켜지 않아도 쓰게 한다. 판매자가 꺼 둔 것은 켜지 않는다.
    func useNewEngines() {
        let saved = UserDefaults.standard
        if ImageEngine.isInstalled, !tidy, saved.object(forKey: "tidy") == nil { tidy = true }
        if Motion.isInstalled, !motion, saved.object(forKey: "motion") == nil, !fast { motion = true }
        Task { await usage.refresh() }
    }

    // MARK: 숏폼과 상세페이지가 함께 쓰는 것

    /// 비교와 연출 이미지를 쓸지. 비교 결과는 두 탭이 함께 쓴다.
    @Published var enhance = true { didSet { if !enhance, live { live = false } } }
    @Published var prep: Prep?
    /// 결과물에서 빼기로 한 이미지.
    @Published var excluded: Set<UUID> = []

    // MARK: 숏폼

    @Published var voice = true
    /// 음성 안내에 쓸 목소리와 빠르기. 다음에 켤 때도 이어 쓴다.
    @Published var speaker = Voice.saved { didSet { speaker.save() } }
    @Published var music = true
    /// 이미지 장면을 동영상으로 움직이게 한다. 다음에 켤 때도 이어 쓴다. 고른 적이 없으면 빠르게 만들 때만 꺼 둔다.
    @Published var motion = Motion.isInstalled && (UserDefaults.standard.object(forKey: "motion") as? Bool ?? !UserDefaults.standard.bool(forKey: "fast")) { didSet { UserDefaults.standard.set(motion, forKey: "motion"); if !motion, live { live = false } } }
    /// 사람이 상품을 쓰는 동작으로 숏폼을 채운다. 새 이미지와 동영상이 모두 있어야 하므로 켜면 두 설정도 함께 켠다. 다음에 켤 때도 이어 쓴다.
    @Published var live = LivePerson.isReady && UserDefaults.standard.bool(forKey: "live") { didSet { UserDefaults.standard.set(live, forKey: "live"); if live { if !motion { motion = true }; if !enhance { enhance = true } } } }
    /// 숏폼을 3~4분에 만든다. 새 비교, 구성안, 다시 그리기를 건너뛴다. 동영상 장면도 켜면 그만큼 더 걸린다. 다음에 켤 때도 이어 쓴다.
    @Published var fast = UserDefaults.standard.bool(forKey: "fast") { didSet { UserDefaults.standard.set(fast, forKey: "fast") } }
    /// 구성을 따라 만들 참고영상.
    @Published var reference: ReferenceVideo?
    @Published var isReadingReference = false
    var referenceTask: Task<Void, Never>?

    @Published var shortsRun = MakingRun()
    @Published var shortsCopy: ShortsCopy?
    @Published var shortsFolder: URL?
    /// 캡컷에서 편집할 재료와, 그것을 저장하는 상태.
    var shortsParts: EditParts?
    @Published var editState = EditState.idle
    /// 장면마다 쓴 이미지.
    @Published var shortsImages: [String: Asset] = [:]
    /// 지금 보이는 영상을 만들 때의 AI 안내 문구
    @Published var shortsNotice = ""
    var shortsShots: [Asset] { (shortsCopy?.shots ?? []).compactMap { shortsImages[$0.key] }.filter(\.staged) }

    // MARK: 상세페이지

    @Published var pageWidth = Settings.detailWidth
    @Published var detailRun = MakingRun()
    @Published var detailCopy: DetailCopy?
    @Published var detailFolder: URL?
    /// 구역마다 쓴 이미지.
    @Published var detailImages: [String: Asset] = [:]
    var detailShots: [Asset] { (detailCopy?.shots ?? []).compactMap { detailImages[$0.key] }.filter(\.staged) }

    /// 전에 만든 페이지를 열어 보는 중이면 그 페이지. 닫으면 이번에 만든 결과가 다시 보인다.
    @Published var past: PastPage?
    var shownPage: URL? { past?.folder ?? detailFolder }

    /// 편집하는 중이면 그 페이지. 저장하기 전에는 파일이 바뀌지 않는다.
    @Published var detailCut: PageCut?
    @Published var detailCutProblem: String?
    @Published var isSavingCut = false
    /// 글자를 고치려고 열어 둔 원래 페이지.
    @Published var detailSheet: TextSheet?
    @Published var isOpeningTexts = false
    @Published var isDrawingTexts = false

    // MARK: 제품 이미지. 필터와 장수는 다음에 켤 때도 이어 쓴다.

    let finder = ProductFinder()
    @Published var filters = Set((UserDefaults.standard.stringArray(forKey: "filters") ?? []).compactMap(ShootFilter.init)) { didSet { UserDefaults.standard.set(filters.map(\.rawValue), forKey: "filters") } }
    @Published var shootCount = min(Settings.shootMax, max(1, UserDefaults.standard.object(forKey: "shootCount") as? Int ?? 4)) { didSet { UserDefaults.standard.set(shootCount, forKey: "shootCount") } }
    @Published var shootRun = MakingRun()
    @Published var shoot: PhotoShoot.Result?

    // MARK: 지금 하는 일

    let usage = UsageBoard()
    var isWorking: Bool { shortsRun.phase.isWorking || detailRun.phase.isWorking || shootRun.phase.isWorking }
    var isBusy: Bool { isWorking || cleaning != nil }
}
