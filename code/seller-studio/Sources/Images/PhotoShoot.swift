import CoreGraphics
import Foundation

/// 새로 만든 제품 이미지 하나.
struct ShootImage: Identifiable, @unchecked Sendable {
    let id = UUID()
    let image: CGImage, name: String
    /// 쇼핑몰의 대표 이미지는 보통 1000px 이상을 권하므로, 그보다 작게 그렸으면 키워 저장한다.
    var file: (data: Data, ext: String)? {
        let side = CGFloat(1000), ready = image.width < Int(side) ? image.resized(to: CGSize(width: side, height: side)) ?? image : image
        return ready.jpeg(quality: 0.95).map { ($0, "jpg") }
    }
}

/// 올린 사진 속 상품을 고른 필터의 장소와 분위기에서 새로 찍은 것처럼 그린다.
enum PhotoShoot {
    struct Result: Sendable { var images: [ShootImage]; var notes: [String]; var folder: URL }

    static func make(photos: [CGImage], info: ProductInfo, filters: Set<ShootFilter>, count: Int, root: URL = Output.root, step: @escaping @Sendable (String) -> Void) async throws -> Result {
        let mixes = ShootFilter.mixes(filters, count: min(max(1, count), Settings.shootMax))
        guard !photos.isEmpty, !mixes.isEmpty else { throw AppError("제품 사진과 필터를 먼저 골라 주세요.") }
        let title = info.name.trimmed.isEmpty ? "제품 이미지" : info.name.trimmed
        step("상품의 모습을 살펴보고 필터에 맞는 장면을 정하고 있어요")
        let shots: [Shot], made: Studio.Drawn, mixed: Bool, planning = "상품 살펴보기와 장면 정하기", drawing = "이미지 \(mixes.count)장 그리기와 검사"
        if ImageEngine.isInstalled {
            // 모델을 켜는 동안 상품 모습을 읽고 장면을 정한다.
            (shots, made, mixed) = try await ImageEngine.open(photos: photos) { painter in
                let (shots, look) = try await WorkLog.step(planning) {
                    async let looking = CopyWriter.look(photos: photos, info: info)
                    async let writing = scenes(mixes, info: info, photos: photos)
                    return (Self.shots(mixes, try await writing), await looking)
                }
                return (shots, try await WorkLog.step(drawing) { try await ShotPainter.paint(shots, spares: [], product: look?.text, name: title, look: look, photos: photos, painter: painter, step: step) }, look?.isApart == true)
            }
        } else {
            shots = Self.shots(mixes, try await WorkLog.step(planning) { try await scenes(mixes, info: info, photos: photos) })
            mixed = false
            made = try await WorkLog.step(drawing) { try await Studio.order(shots, concept: "", name: title, photos: photos, step: step) }
        }
        try Task.checkCancellation()
        let images = shots.enumerated().compactMap { i, shot in made.images[shot.key].map { ShootImage(image: $0, name: mixes[i].name) } }
        guard !images.isEmpty else { throw AppError("쓸 수 있는 제품 이미지를 만들지 못했어요. \(made.reasons.first { !$0.isEmpty }.map { "까닭: \($0) " } ?? "")\(mixed ? "한 가지 상품의 사진만 올려" : "상품이 크고 또렷하게 나온 사진으로") 다시 시도해 주세요.") }
        var notes: [String] = []
        if mixed { notes.append("올린 사진에 서로 다른 상품이 있어서 섞이지 않게 하나씩 나눠 만들었어요. 한 가지만 필요하면 그 상품의 사진만 올려 주세요.") }
        if images.count < shots.count { notes.append("\(shots.count)장 중 \(shots.count - images.count)장은 상품이 실제와 달라 보여 뺐어요.") }
        if made.guessed || photos.count == 1 { notes.append("사진에 안 보이는 부분은 AI가 짐작해 그렸을 수 있어요. 실제 상품과 같은지 확인해 주세요.") }
        return Result(images: images, notes: notes, folder: try save(images, title: title, root: root))
    }

    private static func shots(_ mixes: [ShootFilter.Mix], _ scenes: [String]) -> [Shot] {
        zip(mixes, scenes).enumerated().map { i, one in
            let (mix, scene) = one
            return Shot(key: "shoot\(i)", scene: scene, text: "쇼핑몰에 올릴 제품 사진. \(mix.guide). 고친 장면(fix)에도 이 장소, 분위기, 계절을 그대로 지킬 것\(mix.isDark ? ". 일부러 어둡게 찍은 사진이므로 어두운 배경과 그림자 때문에 조금 짙어 보이는 색은 감점하지 말 것. 다만 상품의 큰 부분이 배경에 묻힐 만큼 어두워 색이나 모양을 알아보기 어려우면 fits는 false" : "")",
                        ratio: 1, space: "The whole product is large and sharp in the center, fully inside the frame with a small margin on every side.", solo: true, dark: mix.isDark)
        }
    }

    /// 필터 안에서 이 상품에 어울리는 장면을 정한다. AI가 답하지 못하면 준비해 둔 장면을 쓴다.
    private static func scenes(_ mixes: [ShootFilter.Mix], info: ProductInfo, photos: [CGImage]) async throws -> [String] {
        struct Reply: Codable { var scenes: [String] }
        var turns: [ShootFilter.Mix: Int] = [:]
        let plain = mixes.map { mix in defer { turns[mix, default: 0] += 1 }; return mix.plain(turns[mix, default: 0]) }
        let list = mixes.enumerated().map { "[\($0.offset + 1)] \($0.element.guide)" }.joined(separator: "\n")
        let prompt = """
        \(CopyWriter.facts(info))

        첨부한 사진 속 상품으로 쇼핑몰에 올릴 제품 사진을 새로 찍습니다. 아래 번호마다 이미지 생성 모델에 보낼 영어 장면을 하나씩 정하세요. 명령 실행이나 파일 읽기는 하지 말고 바로 답하세요.
        \(list)

        - 영어 40단어 이내로 "The same <상품 종류>"로 시작해 놓인 곳, 배경, 빛, 소품을 구체적으로 적습니다. 상품의 색과 부품은 적지 않습니다.
        - 번호에 적힌 장소, 분위기, 계절을 모두 꼭 지키고, 서로 맞지 않아 보여도 한 장면에 자연스럽게 섞습니다. 예를 들어 욕실과 겨울이면 욕실 창밖에 흐린 눈 풍경을 둡니다. 그 안에서 이 상품을 실제로 두거나 쓸 만한 자리를 고릅니다. 음식은 그릇째 탁자 위에, 가구는 바닥에 둡니다.
        - 상품 하나만 주인공입니다. 사람, 손, 동물, 글자, 상표, 화면, 다른 조명은 넣지 않습니다. 소품은 단순한 것 두 개까지만 쓰고 상품보다 작고 흐리게 둡니다. 같은 종류의 다른 상품은 넣지 않습니다.
        - "어두운" 장면도 배경만 어둡고, 빛은 정면에서 상품 전체를 위부터 아래까지 고르게 비춥니다. 한쪽에서만 비추거나 역광으로 하지 않습니다.
        - 상품의 각도는 적지 않습니다. 상품이 화면에 크게 나오고 배경은 단순하게 흐립니다.
        - 같은 필터가 여러 번 나오면 놓인 곳, 배경색, 소품, 빛의 방향을 서로 뚜렷하게 다르게 합니다.
        - scenes는 번호 순서대로 정확히 \(mixes.count)개입니다.
        """
        do {
            let reply: Reply = try await CopyWriter.ask(prompt, schema: Schema.object([("scenes", Schema.strings)]), photos: Array(photos.prefix(2)), side: 640)
            guard reply.scenes.count == mixes.count else { return plain }
            let scenes = zip(reply.scenes, plain).map { scene, plain in scene.lowercased().hasPrefix("the same") && !scene.contains(#/[가-힣]/#) ? scene.trimmed : plain }
            for (i, scene) in scenes.enumerated() { CommandLog.note("[장면 \(i + 1) \(mixes[i].name)] \(scene)") }
            return scenes
        } catch {
            if error is CancellationError || Task.isCancelled { throw CancellationError() }
            return plain
        }
    }

    /// 앱을 꺼도 남도록 결과 폴더에도 저장한다.
    private static func save(_ images: [ShootImage], title: String, root: URL) throws -> URL {
        let folder = try Output.newFolder(name: title, kind: "제품 이미지", root: root)
        do {
            for (i, one) in images.enumerated() { try one.file?.data.write(to: folder.appendingPathComponent(String(format: "%02d_%@.jpg", i + 1, one.name.replacingOccurrences(of: " ", with: "-")))) }
            return folder
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw AppError("제품 이미지를 저장하지 못했어요. (\(error.localizedDescription))")
        }
    }
}
