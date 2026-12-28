import AppKit

/// 화면 없이 만드는 테스트용 실행 방법.
/// SellerStudio --cli shorts|detail --photo a.jpg [--photo b.jpg] [--name ..] [--features ..] [--shipping ..]
///   [--width 860|780] [--out 폴더] [--basic] [--full] [--staged 연출.jpg] [--no-voice] [--no-music]
///   [--copy 문구.json [--check 저장한 문구도 사실 확인]] [--recent "전에 만든 디자인"]
enum CommandLineTool {
    static func start() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        Task { @MainActor in
            do { try await run(Array(CommandLine.arguments.dropFirst(2))); exit(0) } catch {
                FileHandle.standardError.write(Data("실패: \(error.localizedDescription)\n".utf8))
                exit(1)
            }
        }
        app.run()
    }

    @MainActor
    private static func run(_ args: [String]) async throws {
        func values(_ flag: String) -> [String] {
            args.indices.filter { args[$0] == flag && $0 + 1 < args.count }.map { args[$0 + 1] }
        }
        func value(_ flag: String) -> String { (values(flag).last ?? "").replacingOccurrences(of: "\\n", with: "\n") }
        let photos = try values("--photo").map { path -> CGImage in
            guard let photo = Photo.load(URL(fileURLWithPath: path)) else { throw AppError("사진을 열 수 없어요: \(path)") }
            return photo.image
        }
        guard !photos.isEmpty else { throw AppError("--photo로 사진을 1장 이상 넣어 주세요.") }
        let info = ProductInfo(name: value("--name"), features: value("--features"), shipping: value("--shipping"))
        // look은 이미지 모델에 보낼 상품 모습만 읽어 본다.
        if args.first == "look" { return print(await CopyWriter.look(photos: photos, info: info)?.text ?? "읽지 못했어요.") }
        // draw는 상품 모습과 장면을 직접 적어 이미지만 그려 본다. 코덱스를 쓰지 않는다.
        if args.first == "draw" {
            struct Given: Decodable { var text: String; var items: [CopyWriter.Look.Item]; var marked: Bool }
            let given = try JSONDecoder().decode(Given.self, from: Data(value("--look").utf8))
            let look = CopyWriter.Look(text: given.text, color: nil, items: given.items, marked: given.marked), scenes = values("--scene"), folder = value("--out")
            try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
            for (i, item) in look.items.enumerated() { print("상품 \(i + 1): \(ImageEngine.holdsProduct(photos[item.photo], item.box) ? "자리 맞음" : "자리 틀림")") }
            try await ImageEngine.open(photos: photos) { painter in
                let jobs = scenes.enumerated().map { i, scene in
                    let chosen = look.pick(scene, turn: i)
                    return ImageEngine.Job(scene: chosen.scene, space: "Product large as the hero, fully inside the frame.", width: 640, height: 800, item: chosen.item)
                }
                for (i, job) in jobs.enumerated() {
                    let number = try await painter.add(job, prompt: ImageEngine.prompt(job, scene: job.scene, product: look.text))
                    print("\(i + 1): \(job.item?.text ?? "사진 전체")")
                    try await painter.image(number)?.jpeg(quality: 0.92)?.write(to: URL(fileURLWithPath: "\(folder)/\(i + 1).jpg"))
                }
            }
            return
        }
        let root = value("--out").isEmpty ? Output.root : URL(fileURLWithPath: value("--out"))
        let basic = args.contains("--basic")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        // --full은 비교와 새 이미지까지 만든다. --copy는 전에 저장한 문구(JSON)를, --staged는 이미 만든 이미지를 다시 쓴다.
        let full = args.contains("--full")
        let prep = full ? try await Studio.compare(photos: photos, info: info, key: "", reuse: nil) { print($0) } : Prep(key: "")
        if prep.outOfQuota, !ImageEngine.isInstalled { throw AppError(prep.notes.last ?? "") }
        let saved = try values("--copy").last.map { try Data(contentsOf: URL(fileURLWithPath: $0)) }
        let real = photos.map { Asset(image: $0, staged: false) }
        let staged = values("--staged").compactMap { Photo.load(URL(fileURLWithPath: $0)).map { Asset(image: $0.image, staged: true) } }
        /// 문구와 이미지를 만든다. 저장한 문구를 쓰면 사실 확인은 건너뛴다.
        func make<Copy: SellingCopy>(_ write: @escaping @Sendable () async throws -> Copy, fallback: (Copy) -> [String: Asset]) async throws -> (Copy, [String: Asset]) {
            var made: (Copy, [String: Asset])
            if full { made = try await Studio.create(info: info, photos: photos, step: { print($0) }, write: write) } else {
                var copy = try await write()
                if saved == nil || args.contains("--check"), !basic { copy = try await copy.checked(info: info, photos: photos) }
                made = (copy, staged.isEmpty ? fallback(copy) : Dictionary(uniqueKeysWithValues: zip(copy.shots.map(\.key), staged)))
            }
            made.0.checkItems = prep.notes + made.0.checkItems
            return made
        }
        let folder: URL
        switch args.first {
        case "shorts":
            let recent = values("--recent")
            let (copy, images) = try await make({
                if let saved { return try JSONDecoder().decode(ShortsCopy.self, from: saved) }
                return basic ? CopyWriter.basicShorts(photos: photos, info: info) : try await CopyWriter.shorts(photos: photos, info: info, market: prep.market, recent: recent)
            }, fallback: { Studio.fallback($0, photos: real) })
            print(String(decoding: try encoder.encode(copy), as: UTF8.self))
            print("장면 \(copy.scenes.count)개, 이미지 \(images.count)/\(copy.shots.count)장\n디자인: \(copy.signature)")
            folder = try await Maker.shorts(copy: copy, info: info, images: images, market: prep.market, voice: !args.contains("--no-voice"),
                                            music: !args.contains("--no-music"), root: root) { _ in }
        case "detail":
            let recent = values("--recent")
            let (copy, images) = try await make({
                if let saved { return try JSONDecoder().decode(DetailCopy.self, from: saved) }
                return basic ? CopyWriter.basicDetail(photos: photos, info: info) : try await CopyWriter.detail(photos: photos, info: info, market: prep.market, recent: recent)
            }, fallback: { Studio.fallback($0, photos: real) })
            print(String(decoding: try encoder.encode(copy), as: UTF8.self))
            print("구역 \(copy.sections.count)개, 이미지 \(images.count)/\(copy.shots.count)장\n디자인: \(copy.signature)")
            folder = try await Maker.detail(copy: copy, info: info, images: images, market: prep.market, width: Int(value("--width")) ?? 860, root: root)
        default: throw AppError("shorts나 detail을 적어 주세요.")
        }
        print("저장: \(folder.path)")
    }
}
