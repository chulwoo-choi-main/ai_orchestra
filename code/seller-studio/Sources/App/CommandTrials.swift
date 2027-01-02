import CoreGraphics
import Foundation

/// 기능 하나만 따로 해 보는 명령.
extension CommandLineTool {
    @MainActor
    static func usage() async {
        for ai in Assistant.allCases {
            switch await AIUsage.read(ai) {
            case .limits(let limits): for limit in limits { print("\(ai.rawValue) \(limit.span): \(limit.left)% 남음, \(limit.reset.map { UsagePanel.full($0) } ?? "채워지는 때 모름")") }
            case .problem(let text): print("\(ai.rawValue): \(text)")
            }
        }
        for ai in LocalAI.allCases { print("\(ai.name) \(ai.model): 제한 없음, \(ai.today)") }
    }

    /// tools/voices에 담을 미리 듣기 소리를 만든다. 음성 모델이나 기본 빠르기를 바꾸면 다시 만든다.
    static func voices(_ args: Arguments) async throws {
        let out = args.value("--out")
        guard !out.isEmpty else { throw AppError("--out으로 저장할 폴더를 적어 주세요.") }
        try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        for kind in Voice.kinds {
            let sound = try await Audio.speak([Voice.sample], voice: Voice(id: kind.id))[0]
            try Audio.save(sound, to: URL(fileURLWithPath: "\(out)/\(kind.id).m4a"))
            print("\(kind.id) \(String(format: "%.1f", Double(sound.count) / Audio.rate))초")
        }
    }

    /// 참고영상에서 장면이 바뀌는 때만 찾아 본다.
    static func cuts(_ args: Arguments) async throws {
        let video = try await ReferenceVideo.load(URL(fileURLWithPath: args.value("--reference")))
        for (i, cut) in video.cuts.enumerated() { print(String(format: "%d: %.2f초부터 %.2f초 %@", i + 1, cut.start, cut.seconds, cut.hard ? "바로" : "서서히")) }
        for (i, sheet) in video.sheets.enumerated() where !args.value("--out").isEmpty { try sheet.jpeg(quality: 0.9)?.write(to: URL(fileURLWithPath: "\(args.value("--out"))/sheet\(i + 1).jpg")) }
    }

    /// 판매 중인 상품을 찾고, `--out`이 있으면 상품마다 이미지를 받아 본다. `--url`이면 그 페이지만 읽는다.
    static func find(_ args: Arguments) async throws {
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

    /// 상품 자체를 조사한 결과만 본다.
    static func study(_ args: Arguments) async throws {
        let photos = try args.photos(), start = Date()
        let label = try await ProductResearch.label(photos: photos, info: args.info)
        print("읽은 이름: \(label.brand) \(label.name) / 검색어: \(label.query) / \(Int(Date().timeIntervalSince(start)))초")
        let study = try await ProductResearch.study(label, photos: photos, info: args.info)
        print("\(study.fileText)\n\(Int(Date().timeIntervalSince(start)))초\n\(study.summary)")
    }

    /// 상품의 모습을 읽고, `--out`이 있으면 사진에서 오린 상품을 저장한다.
    static func look(_ args: Arguments) async throws {
        let photos = try args.photos()
        guard let look = await CopyWriter.look(photos: photos, info: args.info) else { return print("읽지 못했어요.") }
        print(look.text)
        guard !args.value("--out").isEmpty else { return }
        let out = URL(fileURLWithPath: args.value("--out"))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        for (i, cut) in (look.printed(in: photos) + look.cutouts(in: photos).map(\.product)).enumerated() { try cut.sample()?.jpeg(quality: 0.9)?.write(to: out.appendingPathComponent("cut\(i + 1).jpg")) }
    }

    static func shoot(_ args: Arguments) async throws {
        let filters = try args.values("--filter").map { name in
            guard let filter = ShootFilter(rawValue: name) else { throw AppError("없는 필터예요: \(name)") }
            return filter
        }
        let start = Date(), root = args.value("--out").isEmpty ? Output.root : URL(fileURLWithPath: args.value("--out"))
        FailedImages.root = root
        let result = try await PhotoShoot.make(photos: try args.photos(), info: args.info, filters: Set(filters), count: Int(args.value("--count")) ?? 4, root: root) { print("\(Int(Date().timeIntervalSince(start)))초 \($0.replacingOccurrences(of: "\n", with: " / "))") }
        print("이미지 \(result.images.count)장, \(Int(Date().timeIntervalSince(start)))초\n\((result.notes + ["저장: \(result.folder.path)"]).joined(separator: "\n"))")
    }

    @MainActor static func cut(_ args: Arguments) async throws {
        let folder = URL(fileURLWithPath: args.value("--folder"))
        if args.has("--restore") { return try PageCut.restore(folder) }
        var page = try PageCut(folder: folder)
        for text in args.values("--band") {
            let ends = text.split(separator: "-").compactMap { Int($0) }
            guard ends.count == 2, ends[0] < ends[1], page.canRemove(ends[0]..<ends[1]) else { throw AppError("제거할 수 없는 영역이에요: \(text) (페이지 높이 \(page.height))") }
            page.remove(ends[0]..<ends[1])
        }
        guard args.has("--texts") || args.has("--edit") else { return try finish(page, nil) }
        guard let file = page.page else { throw AppError("글자를 고칠 수 없는 페이지예요.") }
        let (sheet, layouts) = try await TextSheet.open(page, file)
        page.place(layouts)
        if args.has("--texts") { for text in sheet.texts.values.sorted(by: { $0.id < $1.id }) { print("\(text.id) | \(Int(text.size)) \(text.color) \(text.accent ?? "-") \(text.weight) | \(text.text.replacingOccurrences(of: "\n", with: "⏎"))") } }
        guard args.has("--edit") else { return }
        for (id, edit) in try JSONDecoder().decode([Int: TextEdit].self, from: Data((args.values("--edit").last ?? "").utf8)) { page.edit(id, "") { $0 = edit } }
        let start = Date(), count = page.stale.count
        while let i = page.stale.first { page.redraw(i, page.wanted(i), try await sheet.draw(page.texts, section: i)) }
        print(String(format: "구역 %d개를 %.2f초에 다시 그림", count, Date().timeIntervalSince(start)))
        try finish(page, page.isWhole ? try await sheet.html(page.texts) : nil)
    }

    private static func finish(_ page: PageCut, _ text: String?) throws {
        try page.save(text: text)
        print("높이 \(page.height), 붙인 자리 \(page.seams)")
    }

    /// 앱을 처음 켰을 때와 같은 방법으로 설치한다.
    @MainActor static func setup(_ args: Arguments) async throws {
        let names = args.values("--item"), wanted = try names.map { name in
            guard let item = SetupItem(rawValue: name) else { throw AppError("없는 항목이에요: \(name). \(SetupItem.allCases.map(\.rawValue).joined(separator: ", ")) 중에서 골라 주세요.") }
            return item
        }
        if !args.has("--list") {
            let installer = Installer.shared
            installer.refresh()
            let watch = installer.$states.sink { states in
                print(SetupItem.allCases.compactMap { item in states[item].map { "\(item.rawValue) \($0)" } }.joined(separator: " | "))
            }
            defer { watch.cancel() }
            await installer.install(names.isEmpty ? SetupItem.missing : wanted)
            if let problem = installer.problem { throw AppError(problem) }
        }
        for item in SetupItem.allCases { print("\(item.name): \(item.isInstalled ? "설치됨" : item.fits ? "설치 안 됨" : "이 맥에서 쓸 수 없음")") }
    }

    /// 저장해 둔 결과를 쓰지 않고 새로 지워 본다.
    static func clean(_ args: Arguments) async throws {
        let photos = try args.photos(), folder = args.value("--out")
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let results = try await PhotoCleaner.clean(photos: photos, keys: photos.map { _ in "" }) { print($0) }
        for (i, result) in results.enumerated() { try result.image?.jpeg(quality: 0.95)?.write(to: URL(fileURLWithPath: "\(folder)/\(i + 1).jpg")) }
        print(PhotoCleaner.notes(results).joined(separator: "\n"))
    }

    /// 상품 모습과 장면을 직접 적어 이미지만 그려 본다. AI에 묻지 않는다.
    static func draw(_ args: Arguments) async throws {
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
}
