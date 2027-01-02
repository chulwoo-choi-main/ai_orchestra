import Foundation

/// `settings.env`에 모아 둔 설정값. 빌드할 때 앱에 함께 들어간다.
/// 빠지거나 잘못 적은 값이 있으면 앱이 시작할 때 멈춘다. `build.sh`가 `--cli settings`로 먼저 확인하므로 그런 앱은 만들어지지 않는다.
enum Settings {
    // 저장 위치
    static let resultsFolder = text("RESULTS_DIR")
    static let fallbackFolder = url("FALLBACK_DIR")
    static let failedFolder = text("FAILED_DIR")
    static let imageEngine = url("IMAGE_ENGINE_DIR")
    static let videoEngine = url("VIDEO_ENGINE_DIR")
    static let voiceEngine = url("VOICE_ENGINE_DIR")
    static let voiceNatural = url("VOICE_NATURAL_DIR")

    // AI 프로그램
    static let codexPaths = list("CODEX_PATHS")
    static let claudePaths = list("CLAUDE_PATHS")
    static let antigravityPaths = list("ANTIGRAVITY_PATHS")
    static let capcutID = text("CAPCUT_ID")
    static let codexModels = list("CODEX_MODELS")
    static let claudeModel = text("CLAUDE_MODEL")
    static let aiLargePhotos = number("AI_LARGE_PHOTOS", in: 1...100)
    static let aiMaxPhotos = number("AI_MAX_PHOTOS", in: 1...100)

    // 기다리는 시간(초)
    static let answerTimeout = TimeInterval(number("ANSWER_TIMEOUT"))
    static let searchTimeout = TimeInterval(number("SEARCH_TIMEOUT"))
    static let antigravityImageTimeout = TimeInterval(number("ANTIGRAVITY_IMAGE_TIMEOUT"))
    static let imagePeopleSteps = number("IMAGE_PEOPLE_STEPS", in: 1...50)
    static let imageEngineTimeout = TimeInterval(number("IMAGE_ENGINE_TIMEOUT"))
    static let videoEngineTimeout = TimeInterval(number("VIDEO_ENGINE_TIMEOUT"))
    static let voiceEngineTimeout = TimeInterval(number("VOICE_ENGINE_TIMEOUT"))
    static let quotaRest = TimeInterval(number("QUOTA_REST"))
    static let usageTimeout = TimeInterval(number("USAGE_TIMEOUT"))
    static let usageRefresh = TimeInterval(number("USAGE_REFRESH"))

    // 이미지
    static let referenceSize = number("REFERENCE_SIZE")
    static let secondReferenceSize = number("SECOND_REFERENCE_SIZE")
    static let passScore = number("PASS_SCORE", in: 1...5)
    static let fastImages = number("FAST_IMAGES", in: 1...12)
    static let redraws = number("REDRAWS", in: 0...20)
    static let lessonsSameProduct = number("LESSONS_SAME_PRODUCT", in: 0...100)
    static let lessonsOtherProducts = number("LESSONS_OTHER_PRODUCTS", in: 0...100)

    // 동영상
    static let videoPixels = number("VIDEO_PIXELS", in: 100_000...600_000)
    static let videoPeoplePixels = number("VIDEO_PEOPLE_PIXELS", in: 100_000...600_000)

    // 처음 설치
    /// 상세페이지와 숏폼의 기본 폰트.
    static let defaultFont = text("FONT_DEFAULT")
    /// 설치할 폰트의 이름. `:` 뒤의 확인값은 `install-fonts.sh`가 쓴다.
    static let fontFiles = list("FONT_FILES").map { String($0.prefix { $0 != ":" }) }

    // 비교
    static let marketKeepDays = number("MARKET_KEEP_DAYS", in: 0...365)

    // 판매 중인 상품 찾기와 제품 이미지 만들기
    static let linkOnlyShops = list("LINK_ONLY_SHOPS")
    /// 브라우저로 여는 검색 화면. 주소의 {}에 상품명이 들어간다.
    static let searchSites: [(name: String, address: String)] = list("SEARCH_SITES").map { site in
        let parts = site.split(separator: "|").map { String($0).trimmed }
        guard parts.count == 2, parts[1].hasPrefix("https://"), parts[1].contains("{}") else { stop("SEARCH_SITES에는 '이름|https://주소{}'를 쉼표로 이어 적어 주세요: \(site)") }
        return (parts[0], parts[1])
    }
    static let shopImages = number("SHOP_IMAGES", in: 1...60)
    static let shootMax = number("SHOOT_MAX", in: 1...10)
    static let shootSize: Int = {
        let side = number("SHOOT_SIZE", in: 512...1536)
        guard side % 16 == 0 else { stop("SHOOT_SIZE에는 16의 배수를 적어 주세요.") }
        return side
    }()

    // 화면
    static let referenceMaxSeconds = number("REFERENCE_MAX_SECONDS", in: 5...300)
    static let referenceMaxScenes = number("REFERENCE_MAX_SCENES", in: 2...60)
    static let detailWidth: Int = {
        let width = number("DETAIL_WIDTH")
        guard [860, 780].contains(width) else { stop("DETAIL_WIDTH에는 860이나 780을 적어 주세요.") }
        return width
    }()
    static let designHistory = number("DESIGN_HISTORY")

    /// 화면에서 고르기 전에 쓰는 목소리와 빠르기.
    static let voiceName: String = {
        let name = text("VOICE_NAME")
        guard Voice.kinds.contains(where: { $0.id == name }) else { stop("VOICE_NAME에는 \(Voice.kinds.map(\.id).joined(separator: ", ")) 중 하나를 적어 주세요.") }
        return name
    }()
    static let voiceSpeed: Double = {
        let speed = decimal("VOICE_SPEED")
        guard Voice.speeds.contains(speed) else { stop("VOICE_SPEED에는 \(Voice.speeds.lowerBound)부터 \(Voice.speeds.upperBound)까지 적어 주세요.") }
        return speed
    }()

    /// 이미지·동영상·음성 엔진(파이썬)에 환경 변수로 넘기는 값. 여기서 먼저 확인해 엔진이 도중에 멈추지 않게 한다.
    static let engineEnvironment = [
        "IMAGE_STEPS": "\(number("IMAGE_STEPS", in: 1...50))", "VOICE_STEPS": "\(number("VOICE_STEPS", in: 1...100))",
        "VIDEO_STEPS": "\(number("VIDEO_STEPS", in: 4...7))",
    ]

    /// 모든 값을 한 번씩 읽어 잘못된 것이 있으면 바로 멈춘다.
    static func check() {
        _ = (resultsFolder, fallbackFolder, failedFolder, imageEngine, videoEngine, voiceEngine, voiceNatural)
        _ = (codexPaths, claudePaths, antigravityPaths, capcutID, codexModels, claudeModel)
        _ = (answerTimeout, searchTimeout, antigravityImageTimeout, imageEngineTimeout, videoEngineTimeout, voiceEngineTimeout, quotaRest, usageTimeout, usageRefresh)
        _ = (referenceSize, secondReferenceSize, passScore, fastImages, redraws, lessonsSameProduct, lessonsOtherProducts)
        _ = (videoPixels, videoPeoplePixels, defaultFont, fontFiles, marketKeepDays, linkOnlyShops, searchSites.count, shopImages, shootMax, shootSize)
        _ = (aiLargePhotos, aiMaxPhotos, referenceMaxSeconds, referenceMaxScenes, detailWidth, designHistory, voiceName, voiceSpeed, engineEnvironment)
    }

    // MARK: 읽기

    private static let values: [String: String] = {
        guard let file = Bundle.main.url(forResource: "settings", withExtension: "env"), let text = try? String(contentsOf: file, encoding: .utf8) else {
            stop("앱 안에 settings.env가 없어요.")
        }
        var values: [String: String] = [:]
        for line in text.components(separatedBy: .newlines).map(\.trimmed) where !line.isEmpty && !line.hasPrefix("#") {
            guard let found = line.wholeMatch(of: #/([A-Z_]+)="([^"$`\\]*)"/#) else { stop("이 줄을 읽을 수 없어요: \(line)") }
            let name = String(found.output.1)
            guard values[name] == nil else { stop("\(name)이(가) 두 번 적혀 있어요.") }
            values[name] = String(found.output.2)
        }
        return values
    }()

    private static func text(_ name: String) -> String {
        guard let value = values[name]?.trimmed, !value.isEmpty else { stop("\(name) 값이 없어요.") }
        return value
    }
    private static func number(_ name: String, in range: ClosedRange<Int> = 1...100_000) -> Int {
        guard let value = Int(text(name)), range.contains(value) else { stop("\(name)에는 \(range.lowerBound)~\(range.upperBound) 사이의 정수를 적어 주세요.") }
        return value
    }
    private static func decimal(_ name: String) -> Double {
        guard let value = Double(text(name)), value > 0, value.isFinite else { stop("\(name)에는 0보다 큰 수를 적어 주세요.") }
        return value
    }
    private static func list(_ name: String) -> [String] { text(name).split(separator: ",").map { String($0).trimmed }.filter { !$0.isEmpty } }
    private static func url(_ name: String) -> URL { URL(fileURLWithPath: (text(name) as NSString).expandingTildeInPath) }

    private static func stop(_ reason: String) -> Never {
        FileHandle.standardError.write(Data("설정 오류(settings.env): \(reason)\n".utf8))
        exit(78)
    }
}
