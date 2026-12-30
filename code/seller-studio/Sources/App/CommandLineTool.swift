import AppKit

/// 화면 없이 만드는 테스트용 실행 방법.
/// SellerStudio --cli settings
/// SellerStudio --cli shorts|detail --photo a.jpg [--photo b.jpg] [--name ..] [--features ..] [--shipping ..]
///   [--width 860|780] [--out 폴더] [--basic] [--full] [--clean 이물질 지우기] [--staged 연출.jpg] [--no-voice] [--no-music] [--motion 장면을 동영상으로] [--fast 숏폼을 빠르게] [--voice F1] [--speed 1.0]
/// SellerStudio --cli clean --photo a.jpg --out 폴더   사진에서 워터마크와 이물질만 지워 본다
/// SellerStudio --cli find --name 상품명 [--out 폴더]   판매 중인 상품과 이미지를 찾는다. `--url 주소`면 그 페이지만 읽는다
/// SellerStudio --cli shoot --photo a.jpg --name .. --filter 카페 [--filter 어두운] [--count 4] --out 폴더   제품 이미지를 만든다
/// SellerStudio --cli voices --out 폴더   목소리마다 미리 듣기 소리를 만든다
///   [--reference 참고영상.mp4]
///   [--copy 문구.json [--check 저장한 문구도 사실 확인] [--shuffle 상세페이지 모양만 다시 뽑기]] [--recent "전에 만든 디자인"]
enum CommandLineTool {
    static func start() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        Task { @MainActor in
            let log = WorkLog()
            var status: Int32 = 0
            do { try await WorkLog.$current.withValue(log) { try await run(Array(CommandLine.arguments.dropFirst(2))) } } catch {
                FileHandle.standardError.write(Data("실패: \(error.localizedDescription)\n".utf8))
                status = 1
            }
            for step in log.steps {
                let end = step.end.map { "\(clockTime($0)) \(step.state == .done ? "완료" : "멈춤"), \(clock(max(1, $0.timeIntervalSince(step.start))))" }
                print("[단계] \(step.name): \(end ?? "마치지 못함")")
            }
            exit(status)
        }
        app.run()
    }

    /// `--이름 값`으로 적은 것.
    private struct Arguments {
        let list: [String]
        func has(_ flag: String) -> Bool { list.contains(flag) }
        func values(_ flag: String) -> [String] { list.indices.filter { list[$0] == flag && $0 + 1 < list.count }.map { list[$0 + 1] } }
        func value(_ flag: String) -> String { (values(flag).last ?? "").replacingOccurrences(of: "\\n", with: "\n") }

        var info: ProductInfo { ProductInfo(name: value("--name"), features: value("--features"), shipping: value("--shipping")) }
        func photos() throws -> [CGImage] {
            let photos = try values("--photo").map { path -> CGImage in
                guard let photo = Photo.load(URL(fileURLWithPath: path)) else { throw AppError("사진을 열 수 없어요: \(path)") }
                return photo.image
            }
            guard !photos.isEmpty else { throw AppError("--photo로 사진을 1장 이상 넣어 주세요.") }
            return photos
        }
        /// 음성 안내에 쓸 목소리. `--no-voice`면 nil.
        func voice() throws -> Voice? {
            if let id = values("--voice").last, !Voice.kinds.contains(where: { $0.id == id }) { throw AppError("없는 목소리예요: \(id). \(Voice.kinds.map(\.id).joined(separator: ", ")) 중에서 골라 주세요.") }
            if let speed = values("--speed").last, !(Double(speed).map(Voice.speeds.contains) ?? false) { throw AppError("--speed는 \(Voice.speeds.lowerBound)~\(Voice.speeds.upperBound) 사이로 적어 주세요.") }
            return has("--no-voice") ? nil : Voice(id: values("--voice").last ?? Settings.voiceName, speed: Double(value("--speed")) ?? Settings.voiceSpeed)
        }
    }

    @MainActor
    private static func run(_ list: [String]) async throws {
        setvbuf(stdout, nil, _IOLBF, 0) // 파일로 이어 써도 진행 상황이 바로 보이게 한다.
        let args = Arguments(list: list)
        switch list.first {
        case "settings": Settings.check()
        case "voices" where !args.value("--out").isEmpty: try await voices(args)
        case "cuts": try await cuts(args)
        case "look": print(await CopyWriter.look(photos: try args.photos(), info: args.info)?.text ?? "읽지 못했어요.")
        case "clean": try await clean(args)
        case "draw": try await draw(args)
        case "find": try await find(args)
        case "shoot": try await shoot(args)
        case "shorts": try await shorts(args)
        case "detail": try await detail(args)
        default: throw AppError("shorts나 detail을 적어 주세요.")
        }
    }

    // MARK: 따로 해 보는 일

    /// tools/voices에 담을 미리 듣기 소리를 만든다. 음성 모델이나 기본 빠르기를 바꾸면 다시 만든다.
    private static func voices(_ args: Arguments) async throws {
        let out = args.value("--out")
        try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        for kind in Voice.kinds {
            let sound = try await Audio.speak([Voice.sample], voice: Voice(id: kind.id))[0]
            try Audio.save(sound, to: URL(fileURLWithPath: "\(out)/\(kind.id).m4a"))
            print("\(kind.id) \(String(format: "%.1f", Double(sound.count) / Audio.rate))초")
        }
    }

    /// 참고영상에서 장면이 바뀌는 때만 찾아 본다.
    private static func cuts(_ args: Arguments) async throws {
        let video = try await ReferenceVideo.load(URL(fileURLWithPath: args.value("--reference")))
        for (i, cut) in video.cuts.enumerated() { print(String(format: "%d: %.2f초부터 %.2f초 %@", i + 1, cut.start, cut.seconds, cut.hard ? "바로" : "서서히")) }
        for (i, sheet) in video.sheets.enumerated() where !args.value("--out").isEmpty { try sheet.jpeg(quality: 0.9)?.write(to: URL(fileURLWithPath: "\(args.value("--out"))/sheet\(i + 1).jpg")) }
    }

    /// 판매 중인 상품을 찾고, `--out`이 있으면 상품마다 이미지를 받아 본다. `--url`이면 그 페이지만 읽는다.
    private static func find(_ args: Arguments) async throws {
        let start = Date(), result: ProductSearch.Result
        if let url = URL(string: args.value("--url")), !args.value("--url").isEmpty {
            let page = try await ShopPage.open(url)
            result = .init(products: [FoundProduct(name: page.name, market: url.host() ?? "", price: page.price, url: page.url, images: page.images)])
        } else { result = try await ProductSearch.find(args.value("--name")) { print($0) } }
        print("찾기 \(Int(Date().timeIntervalSince(start)))초")
        for (i, product) in result.products.enumerated() {
            print("\(i + 1). \(product.name.prefix(50)) | \(product.market) | \(product.price) | 주소 \(product.images.count)개 | \(product.url)")
            guard !args.value("--out").isEmpty else { continue }
            let folder = URL(fileURLWithPath: args.value("--out")).appendingPathComponent("\(i + 1)")
            let images = await ShopPage.pictures(product.images, limit: Settings.shopImages)
            print("   이미지 \(images.count)장: \(images.map { "\($0.width)x\($0.height)" }.joined(separator: " "))")
            _ = try Downloads.save(images.compactMap(\.file), name: product.name, to: folder)
        }
        for product in result.linkOnly { print("링크만: \(product.name.prefix(50)) | \(product.market) | \(product.price) | \(product.url)") }
    }

    private static func shoot(_ args: Arguments) async throws {
        let filters = try args.values("--filter").map { name in
            guard let filter = ShootFilter(rawValue: name) else { throw AppError("없는 필터예요: \(name)") }
            return filter
        }
        let start = Date(), root = args.value("--out").isEmpty ? Output.root : URL(fileURLWithPath: args.value("--out"))
        FailedImages.root = root
        let result = try await PhotoShoot.make(photos: try args.photos(), info: args.info, filters: Set(filters), count: Int(args.value("--count")) ?? 4, root: root) { print("\(Int(Date().timeIntervalSince(start)))초 \($0.replacingOccurrences(of: "\n", with: " / "))") }
        print("이미지 \(result.images.count)장, \(Int(Date().timeIntervalSince(start)))초\n\((result.notes + ["저장: \(result.folder.path)"]).joined(separator: "\n"))")
    }

    /// 저장해 둔 결과를 쓰지 않고 새로 지워 본다.
    private static func clean(_ args: Arguments) async throws {
        let photos = try args.photos(), folder = args.value("--out")
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let results = try await PhotoCleaner.clean(photos: photos, keys: photos.map { _ in "" }) { print($0) }
        for (i, result) in results.enumerated() { try result.image?.jpeg(quality: 0.95)?.write(to: URL(fileURLWithPath: "\(folder)/\(i + 1).jpg")) }
        print(PhotoCleaner.notes(results).joined(separator: "\n"))
    }

    /// 상품 모습과 장면을 직접 적어 이미지만 그려 본다. AI에 묻지 않는다.
    private static func draw(_ args: Arguments) async throws {
        let photos = try args.photos()
        struct Given: Decodable { var text: String; var items: [CopyWriter.Look.Item]; var marked: Bool }
        let given = try JSONDecoder().decode(Given.self, from: Data(args.value("--look").utf8))
        let look = CopyWriter.Look(text: given.text, color: nil, items: given.items, marked: given.marked), scenes = args.values("--scene"), folder = args.value("--out")
        let space = args.values("--space").last ?? "Product large as the hero, fully inside the frame."
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        for (i, item) in look.items.enumerated() { print("상품 \(i + 1): \(ImageEngine.holdsProduct(photos[item.photo], item.box) ? "자리 맞음" : "자리 틀림")") }
        try await ImageEngine.open(photos: photos) { painter in
            let jobs = scenes.enumerated().map { i, scene in
                let chosen = look.pick(scene, turn: i)
                return ImageEngine.Job(scene: chosen.scene, space: space, width: 640, height: 800, item: chosen.item, action: args.has("--eat") ? .eat : nil)
            }
            for (i, job) in jobs.enumerated() {
                let number = try await painter.add(job, prompt: ImageEngine.prompt(job, scene: job.scene, product: look.text))
                print("\(i + 1): \(job.item?.text ?? "사진 전체")")
                try await painter.image(number)?.jpeg(quality: 0.92)?.write(to: URL(fileURLWithPath: "\(folder)/\(i + 1).jpg"))
            }
        }
    }

    // MARK: 끝까지 만들기

    /// 숏폼과 상세페이지가 함께 쓰는 준비. `--full`은 비교와 새 이미지까지 만든다. `--copy`는 전에 저장한 문구(JSON)를, `--staged`는 이미 만든 이미지를 다시 쓴다.
    private struct Job {
        let args: Arguments, info: ProductInfo, photos: [CGImage], root: URL, prep: Task<Prep, Error>, saved: Data?
        var basic: Bool { args.has("--basic") }
        var recent: [String] { args.values("--recent") }
        var real: [Asset] { photos.map { Asset(image: $0, staged: false) } }

        init(_ args: Arguments) async throws {
            let given = try args.photos()
            // `--clean`은 먼저 워터마크와 이물질을 지운다.
            let results = args.has("--clean") ? try await PhotoCleaner.clean(photos: given, keys: given.map { _ in "" }) { print($0) } : []
            (self.args, info, photos) = (args, args.info, results.isEmpty ? given : zip(given, results).map { $1.image ?? $0 })
            root = args.value("--out").isEmpty ? Output.root : URL(fileURLWithPath: args.value("--out"))
            FailedImages.root = root
            prep = Task { [photos, info] in
                var prep = args.has("--full") ? try await Studio.compare(photos: photos, info: info, key: "", reuse: nil, search: !args.has("--fast")) { print($0) } : Prep(key: "")
                if prep.outOfQuota, !ImageEngine.isInstalled { throw AppError(prep.notes.last ?? "") }
                prep.notes += PhotoCleaner.notes(results)
                return prep
            }
            saved = try args.values("--copy").last.map { try Data(contentsOf: URL(fileURLWithPath: $0)) }
        }

        /// 문구와 이미지를 만든다. 저장한 문구를 쓰면 사실 확인은 건너뛴다.
        func make<Copy: SellingCopy & Codable>(_ write: @escaping @Sendable () async throws -> Copy, ready: @escaping @Sendable (Copy) async -> Void = { _ in }, fallback: (Copy) -> [String: Asset]) async throws -> (Copy, [String: Asset]) {
            let saved = saved
            let write: @Sendable () async throws -> Copy = { if let saved { try JSONDecoder().decode(Copy.self, from: saved) } else { try await write() } }
            var made: (Copy, [String: Asset])
            if args.has("--full") { made = try await Studio.create(info: info, photos: photos, fast: args.has("--fast"), step: { print($0) }, after: { [prep] in _ = try await prep.value }, ready: ready, write: write) } else {
                var copy = try await write()
                if saved == nil || args.has("--check"), !basic { copy = try await copy.checked(info: info, photos: photos) }
                let staged = args.values("--staged").compactMap { Photo.load(URL(fileURLWithPath: $0)).map { Asset(image: $0.image, staged: true) } }
                made = (copy, staged.isEmpty ? fallback(copy) : copy.placed(real).merging(zip(copy.shots.map(\.key), staged)) { a, _ in a })
            }
            made.0.checkItems = try await prep.value.notes + made.0.checkItems
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
            print(String(decoding: try encoder.encode(made.0), as: UTF8.self))
            return made
        }
    }

    @MainActor
    private static func shorts(_ args: Arguments) async throws {
        let voice = try args.voice(), job = try await Job(args), info = job.info, photos = job.photos, prep = job.prep, recent = job.recent, basic = job.basic
        let outline = try await args.values("--reference").last.asyncMap { try await ReferenceOutline.read(ReferenceVideo.load(URL(fileURLWithPath: $0)), info: info, photos: photos) }
        if let outline { print("[참고영상] \(outline.mood)\n\(outline.table)") }
        let (copy, images) = try await job.make({
            basic ? CopyWriter.basicShorts(photos: photos, info: info) : try await CopyWriter.shorts(photos: photos, info: info, market: prep.value.market, recent: recent, outline: outline, fast: args.has("--fast"))
        }, ready: { copy in if let voice { await copy.record(voice) } }, fallback: { Studio.fallback($0, photos: job.real) })
        print("장면 \(copy.scenes.count)개, 이미지 \(images.count)/\(copy.shots.count)장\n디자인: \(copy.signature)")
        let made = try await Maker.shorts(copy: copy, info: info, images: images, market: try await prep.value.market, voice: voice, music: !args.has("--no-music"), motion: args.has("--motion") && !args.has("--fast"), root: job.root, step: { print($0) }) { _ in }
        print((made.notes + ["저장: \(made.folder.path)"]).joined(separator: "\n"))
    }

    @MainActor
    private static func detail(_ args: Arguments) async throws {
        let job = try await Job(args), info = job.info, photos = job.photos, prep = job.prep, recent = job.recent, basic = job.basic
        var (copy, images) = try await job.make({
            basic ? CopyWriter.basicDetail(photos: photos, info: info) : try await CopyWriter.detail(photos: photos, info: info, market: prep.value.market, recent: recent)
        }, fallback: { Studio.fallback($0, photos: job.real) })
        // `--shuffle`은 문구와 이미지를 그대로 두고 모양만 다시 뽑는다.
        if args.has("--shuffle") { copy.design.look = DetailPlan.random(recent: recent).look; copy.design.hero = DetailPage.heroLayouts.randomElement()! }
        print("구역 \(copy.sections.count)개, 이미지 \(images.count)/\(copy.shots.count)장\n디자인: \(copy.signature)")
        let folder = try await Maker.detail(copy: copy, info: info, images: images, market: try await prep.value.market, width: Int(args.value("--width")) ?? Settings.detailWidth, root: job.root)
        print("저장: \(folder.path)")
    }
}
