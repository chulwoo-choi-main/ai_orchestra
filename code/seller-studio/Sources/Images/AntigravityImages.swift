import CoreGraphics
import Foundation

/// 이미지 모델이 없을 때 안티그래비티로 이미지를 만든다.
extension Studio {
    /// 이미지 모델이 없으면 안티그래비티에 맡긴다. 빠진 장면은 한 번 더 만든다.
    static func order(_ shots: [Shot], concept: String, name: String, photos: [CGImage], step: @escaping @Sendable (String) -> Void) async throws -> Drawn {
        var result = Drawn()
        for round in 1...2 {
            let missing = shots.filter { result.images[$0.key] == nil }
            if missing.isEmpty { break }
            if round == 2 { step("3/4 어울리지 않는 이미지 \(missing.count)장을 다시 만들고 있어요") }
            let made = try await draw(missing, concept: concept, name: name, photos: photos)
            step("3/4 이미지가 상품 모습과 설명에 맞는지 검사하고 있어요")
            for start in stride(from: 0, to: made.count, by: 4) {
                let batch = Array(made[start..<min(start + 4, made.count)]), review = try await inspect(batch, name: name, scenes: batch.map(\.0.scene), product: nil, photos: photos)
                for (n, image) in review.passed { result.images[batch[n].0.key] = image }
                result.guessed = result.guessed || review.guessed
                result.reasons += review.reasons.values
            }
        }
        return result
    }

    private static func draw(_ shots: [Shot], concept: String, name: String, photos: [CGImage]) async throws -> [(Shot, CGImage)] {
        let references = photos.prefix(4).compactMap { $0.fitted(maxSide: 1024)?.jpeg(quality: 0.9) }
        return try await withThrowingTaskGroup(of: (Shot, CGImage?).self) { group in
            var waiting = shots[...], made: [(Shot, CGImage)] = []
            func next() {
                guard let shot = waiting.popFirst() else { return }
                group.addTask {
                    do { return (shot, try await generate(prompt(shot, concept: concept, name: name), references: references)) } catch is CancellationError {
                        throw CancellationError()
                    } catch let error as QuotaError { throw AppError("\(error.localizedDescription) \(photoOnly)") } catch { return (shot, nil) }
                }
            }
            // 한꺼번에 4장까지만 만든다.
            for _ in 0..<4 { next() }
            while let (shot, image) = try await group.next() {
                if let image { made.append((shot, image)) }
                next()
            }
            return made
        }
    }

    static func size(_ shot: Shot) -> (Int, Int) {
        // 크기를 키우면 시간이 그만큼 늘어난다. 페이지에 작게 놓이는 사진은 작게 만든다.
        let ratio = shot.ratio
        if shot.solo { return (Settings.shootSize, Settings.shootSize) }
        if shot.small { return ratio < 0.7 ? (512, 816) : ratio < 0.9 ? (560, 704) : (544, 544) }
        return ratio < 0.6 ? (640, 1136) : ratio < 0.7 ? (608, 912) : ratio < 0.9 ? (640, 800) : ratio > 1.1 ? (800, 640) : (704, 704)
    }

    static func prompt(_ shot: Shot, concept: String, name: String) -> String {
        let ratio = shot.ratio
        let shape = ratio < 0.6 ? "세로 9:16" : ratio < 0.7 ? "세로로 긴 2:3" : ratio < 0.9 ? "세로 4:5" : ratio > 1.1 ? "가로 5:4" : "정사각형 1:1"
        return """
        상품: \(name)
        이 이미지가 보여 줄 설명: \(shot.text)
        장면: \(shot.scene)
        전체 분위기: \(concept)
        참조 사진은 상품의 생김새만 확인하는 용도야. 상품의 모양, 색, 비율, 무늬는 똑같이 유지하고, 참조 사진의 배경, 구도, 조명, 번호표, 가격표, 스티커, 다른 물건은 절대 가져오지 마.
        설명의 뜻이 사진만 봐도 느껴지는 광고 사진으로, 살아 있는 빛과 움직임, 깊이감을 담아.
        \(shape) 비율. \(shot.space)
        """
    }
}

extension Studio {
    private struct Reply: Decodable { var conversation_id: String; var status: String }

    // MARK: 이미지 엔진이 없을 때 쓰는 안티그래비티

    /// 안티그래비티로 이미지 1장을 만든다.
    static func generate(_ request: String, references: [Data]) async throws -> CGImage? {
        try await Tool.withFolder { dir in
            var names: [String] = []
            for (i, data) in references.enumerated() {
                let url = dir.appendingPathComponent("product\(i + 1).jpg")
                try data.write(to: url)
                names.append(url.path)
            }
            let prompt = """
            다음 파일을 참조 이미지로 써서, 이미지 생성 기능으로 상품 연출 사진을 1장 만들어 줘: \(names.joined(separator: ", "))
            \(request)
            실제 사진처럼 자연스럽게. 글자, 로고, 워터마크, 사람 얼굴은 넣지 마. 코드로 그리지 마.
            이미지가 완성될 때까지 기다린 뒤 파일 경로를 답해.
            """
            let output = try await gemini(["--mode", "accept-edits", "-p", prompt], in: dir, timeout: Settings.antigravityImageTimeout)
            // 만든 이미지는 안티그래비티의 대화 폴더에 저장된다.
            guard let reply = try? JSONDecoder().decode(Reply.self, from: Data(output.utf8)), UUID(uuidString: reply.conversation_id) != nil else { return nil }
            let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".gemini/antigravity-cli/brain/\(reply.conversation_id)")
            for _ in 0..<20 {
                let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey], options: .skipsHiddenFiles)) ?? []
                let images = files.filter { ["jpg", "jpeg", "png", "webp"].contains($0.pathExtension.lowercased()) }
                func date(_ url: URL) -> Date { (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }
                if let newest = images.max(by: { date($0) < date($1) }), let photo = Photo.load(newest) { return photo.image }
                try await Task.sleep(for: .seconds(1))
            }
            return nil
        }
    }
}
