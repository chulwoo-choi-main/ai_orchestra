import AppKit

/// 화면 없이 만드는 테스트용 실행 방법.
/// SellerStudio --cli shorts|detail --photo a.jpg [--photo b.jpg] [--name ..] [--price ..] [--features ..] [--shipping ..]
///   [--width 860|780] [--out 폴더] [--basic] [--full] [--staged 연출.jpg] [--no-voice] [--no-music]
///   [--copy 문구.json] [--recent "전에 만든 디자인"]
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
        let info = ProductInfo(name: value("--name"), price: value("--price"), features: value("--features"), shipping: value("--shipping"))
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
        func pictures(_ shots: [Shot], concept: String, name: String, fallback: [String: Asset]) async throws -> (images: [String: Asset], notes: [String]) {
            if full { return try await Studio.illustrate(shots, concept: concept, name: name, photos: photos) { print($0) } }
            return (staged.isEmpty ? fallback : Dictionary(uniqueKeysWithValues: zip(shots.map(\.key), staged)), [])
        }
        let folder: URL
        switch args.first {
        case "shorts":
            var copy: ShortsCopy
            if let saved { copy = try JSONDecoder().decode(ShortsCopy.self, from: saved) } else if basic { copy = CopyWriter.basicShorts(photos: photos, info: info) } else {
                copy = try await CopyWriter.shorts(photos: photos, info: info, market: prep.market, recent: values("--recent"))
            }
            print(String(decoding: try encoder.encode(copy), as: UTF8.self))
            print("디자인: \(copy.signature)")
            let made = try await pictures(copy.shots, concept: copy.design.concept, name: copy.productName, fallback: Studio.fallback(copy, photos: real))
            copy.checkItems = prep.notes + made.notes + copy.checkItems
            print("확인할 내용: \(copy.checkItems)")
            folder = try await Maker.shorts(copy: copy, info: info, images: made.images, market: prep.market, voice: !args.contains("--no-voice"),
                                            music: !args.contains("--no-music"), root: root) { _ in }
        case "detail":
            var copy: DetailCopy
            if let saved { copy = try JSONDecoder().decode(DetailCopy.self, from: saved) } else if basic { copy = CopyWriter.basicDetail(photos: photos, info: info) } else {
                copy = try await CopyWriter.detail(photos: photos, info: info, market: prep.market, recent: values("--recent"))
            }
            let made = try await pictures(copy.shots, concept: copy.design.concept, name: copy.productName, fallback: Studio.fallback(copy, photos: real))
            copy.checkItems = prep.notes + made.notes + copy.checkItems
            print(String(decoding: try encoder.encode(copy), as: UTF8.self))
            print("디자인: \(copy.signature)")
            folder = try await Maker.detail(copy: copy, info: info, images: made.images, market: prep.market, width: Int(value("--width")) ?? 860, root: root)
        default: throw AppError("shorts나 detail을 적어 주세요.")
        }
        print("저장: \(folder.path)")
    }
}
