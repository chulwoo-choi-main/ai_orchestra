import AppKit

/// 화면 없이 만드는 테스트용 실행 방법.
/// SellerStudio --cli shorts|detail --photo a.jpg [--photo b.jpg] [--name ..] [--price ..] [--features ..] [--shipping ..]
///   [--width 860|780] [--out 폴더] [--basic] [--full] [--staged 연출.jpg] [--no-voice] [--no-music]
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
        var prep = Prep(key: "")
        if args.contains("--full") { prep = try await Studio.prepare(photos: photos, info: info, key: "", reuse: nil) { print($0) } }
        prep.notes.forEach { print($0) }
        // 이미 만들어 둔 연출 이미지를 쓸 때.
        prep.staged += values("--staged").compactMap { Photo.load(URL(fileURLWithPath: $0)).map { Asset(image: $0.image, staged: true) } }
        let assets = photos.map { Asset(image: $0, staged: false) } + prep.staged
        let folder: URL
        switch args.first {
        case "shorts":
            let copy = basic ? CopyWriter.basicShorts(photos: photos, info: info) : try await CopyWriter.shorts(assets: assets, info: info, market: prep.market)
            print(String(decoding: try encoder.encode(copy), as: UTF8.self))
            folder = try await Maker.shorts(copy: copy, info: info, assets: assets, market: prep.market, voice: !args.contains("--no-voice"),
                                            music: !args.contains("--no-music"), root: root) { _ in }
        case "detail":
            let copy = basic ? CopyWriter.basicDetail(photos: photos, info: info) : try await CopyWriter.detail(assets: assets, info: info, market: prep.market)
            print(String(decoding: try encoder.encode(copy), as: UTF8.self))
            folder = try await Maker.detail(copy: copy, info: info, assets: assets, market: prep.market, width: Int(value("--width")) ?? 860, root: root)
        default: throw AppError("shorts나 detail을 적어 주세요.")
        }
        print("저장: \(folder.path)")
    }
}
