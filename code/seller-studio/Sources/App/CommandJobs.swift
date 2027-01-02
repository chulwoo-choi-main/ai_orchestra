import CoreGraphics
import Foundation

/// 숏폼과 상세페이지를 끝까지 만드는 명령.
extension CommandLineTool {
    /// 숏폼과 상세페이지가 함께 쓰는 준비. `--full`은 비교와 새 이미지까지, `--study`는 비교와 상품 조사까지만 한다. `--copy`는 전에 저장한 문구(JSON)를, `--staged`는 이미 만든 이미지를 다시 쓴다.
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
                var prep = args.has("--full") || args.has("--study") ? try await Studio.compare(photos: photos, info: info, key: "", reuse: nil, search: !args.has("--fast")) { print($0) } : Prep(key: "")
                if prep.outOfQuota, !ImageEngine.isInstalled { throw AppError(prep.notes.last ?? "") }
                prep.notes += PhotoCleaner.notes(results)
                return prep
            }
            saved = try args.values("--copy").last.map { try Data(contentsOf: URL(fileURLWithPath: $0)) }
        }

        /// 문구와 이미지를 만든다. 저장한 문구를 쓰면 사실 확인은 건너뛴다.
        func make<Copy: SellingCopy & Codable>(_ write: @escaping @Sendable () async throws -> Copy, studied: Bool = false, ready: @escaping @Sendable (Copy) async -> Void = { _ in }, fallback: (Copy) -> [String: Asset]) async throws -> (Copy, [String: Asset]) {
            let saved = saved
            let write: @Sendable () async throws -> Copy = { if let saved { try JSONDecoder().decode(Copy.self, from: saved) } else { try await write() } }
            var made: (Copy, [String: Asset])
            if args.has("--full") { made = try await Studio.create(info: info, photos: photos, fast: args.has("--fast"), step: { print($0) }, after: { [prep, info] in let market = try await prep.value.market; return studied ? info.told(market) : nil }, ready: ready, write: write) } else {
                var copy = try await write()
                if saved == nil || args.has("--check"), !basic { copy = try await copy.checked(info: studied ? info.told(prep.value.market) : info, photos: photos) }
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
    static func shorts(_ args: Arguments) async throws {
        let voice = try args.voice(), job = try await Job(args), info = job.info, photos = job.photos, prep = job.prep, recent = job.recent, basic = job.basic
        let outline = try await args.values("--reference").last.asyncMap { try await ReferenceOutline.read(ReferenceVideo.load(URL(fileURLWithPath: $0)), info: info, photos: photos) }
        if let outline { print("[참고영상] \(outline.mood)\n\(outline.table)") }
        let (copy, images) = try await job.make({
            basic ? CopyWriter.basicShorts(photos: photos, info: info) : try await CopyWriter.shorts(photos: photos, info: info, market: prep.value.market, recent: recent, outline: outline, fast: args.has("--fast"), motion: args.has("--motion") || args.has("--live"), live: args.has("--live"))
        }, ready: { copy in if let voice { await copy.record(voice) } }, fallback: { Studio.fallback($0, photos: job.real) })
        print("장면 \(copy.scenes.count)개, 이미지 \(images.count)/\(copy.shots.count)장\n디자인: \(copy.signature)")
        let made = try await Maker.shorts(copy: copy, info: info, images: images, market: try await prep.value.market, voice: voice, music: !args.has("--no-music"), motion: args.has("--motion") || args.has("--live"), root: job.root, step: { print($0) }) { _ in }
        if args.has("--capcut") { print("캡컷 편집용: \(try await made.parts.save(for: made.folder) { _ in }.path)") }
        print((made.notes + ["저장: \(made.folder.path)"]).joined(separator: "\n"))
    }

    @MainActor
    static func detail(_ args: Arguments) async throws {
        let job = try await Job(args), info = job.info, photos = job.photos, prep = job.prep, recent = job.recent, basic = job.basic
        var (copy, images) = try await job.make({
            basic ? CopyWriter.basicDetail(photos: photos, info: info) : try await CopyWriter.detail(photos: photos, info: info, market: prep.value.market, recent: recent)
        }, studied: true, fallback: { Studio.fallback($0, photos: job.real) })
        // `--format`은 문구와 이미지를 그대로 두고 양식만 바꿔 본다.
        if let format = DetailFormat.named(args.values("--format").last) {
            (copy.design.format, copy.design.cut) = (format.id, StageCut.able(photos).first)
            copy.design.look = format.fitted(DetailPlan.random(recent: recent).look)
            copy.design.hero = args.values("--hero").last ?? format.heroes.first { $0 != "stage" || copy.design.cut != nil } ?? "frame"
            images.merge(copy.placed(job.real)) { old, _ in old }
        }
        // `--shuffle`은 문구와 이미지를 그대로 두고 모양만 다시 뽑는다.
        if args.has("--shuffle") { copy.design.look = DetailPlan.random(recent: recent).look; copy.design.hero = DetailPage.heroLayouts.randomElement()! }
        print("구역 \(copy.sections.count)개, 이미지 \(images.count)/\(copy.shots.count)장\n디자인: \(copy.signature)")
        let folder = try await Maker.detail(copy: copy, info: info, images: images, market: try await prep.value.market, width: Int(args.value("--width")) ?? Settings.detailWidth, root: job.root)
        print("저장: \(folder.path)")
    }
}
