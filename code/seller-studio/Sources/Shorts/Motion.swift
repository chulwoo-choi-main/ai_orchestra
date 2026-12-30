import AppKit
import Vision

/// 숏폼 장면의 사진을 동영상으로 만든다(LTX-Video 2B). 사진이 두 장이면 첫 사진에서 다음 사진으로 변한다.
enum Motion {
    /// 만들 동영상 하나. `seconds`는 화면에 보일 길이라, 보이지 않을 그림은 만들지 않는다. 가장 길면 약 4초다. `people`은 첫 사진에 사람이나 손이 보이는지다.
    /// `holds`는 끝도 처음 사진으로 묶을지다. 사람이 있거나 따로 시킨 움직임이 없을 때 켜서, 손이 일그러지거나 상품이 돌거나 얼룩이 생기지 않게 한다.
    struct Clip { let images: [CGImage]; let text: String; let key: String; var people = false; var holds = false; var seconds = Motion.seconds
        /// 모델은 8의 배수에 1을 더한 장수만 만든다. 너무 짧으면 움직임이 급해져서 2초쯤은 만든다.
        fileprivate var frames: Int { min(Motion.frames, max(25, Int((seconds * Double(Motion.fps) / 8).rounded(.up)) * 8 + 1)) }
        /// 만들어지는 동영상의 길이(초).
        var length: Double { Double(frames) / Double(Motion.fps) }
    }
    /// `clips`는 부탁한 순서대로이고, 쓰지 못한 것은 nil이다.
    struct Made { var clips: [[URL]?]; var checked = true }

    private static let frames = 49, fps = 12, area = Double(Settings.videoPixels)
    static let seconds = 4.0
    /// 사진이 바뀌는 동영상 하나를 보여 주는 가장 짧은 시간(초).
    static let shortest = 2.2
    /// 판매자에게 알리는 말의 머리. 다시 만들 때 전의 알림을 지우는 데 쓴다.
    static let mark = "동영상 장면: "

    private static var engine: URL { Settings.videoEngine }
    private static var python: URL { engine.appendingPathComponent("env/bin/python") }
    static var isInstalled: Bool {
        FileManager.default.isExecutableFile(atPath: python.path) && ["model", "config", "text"].allSatisfy { FileManager.default.fileExists(atPath: engine.appendingPathComponent($0).path) }
    }

    /// 만든 동영상을 앱이 켜져 있는 동안 기억한다. 문구만 고쳐 다시 만들 때 새로 만들지 않는다.
    @MainActor private static var kept: [String: [URL]] = [:]

    /// 실제 사람이 찍힌 등록 사진은 움직이지 않는다. 그 사람이 하지 않은 행동을 만들지 않기 위해서다.
    static func holdsPerson(_ image: CGImage) -> Bool {
        let body = VNDetectHumanRectanglesRequest(), face = VNDetectFaceRectanglesRequest()
        body.upperBodyOnly = true
        try? VNImageRequestHandler(cgImage: image).perform([body, face])
        return (body.results ?? []).contains { $0.confidence > 0.6 } || (face.results ?? []).contains { $0.confidence > 0.6 }
    }

    /// 사진에 보이는 손의 수와, 사람이나 손이 보이는지.
    static func people(_ image: CGImage) -> (hands: Int, any: Bool) {
        let hand = VNDetectHumanHandPoseRequest()
        hand.maximumHandCount = 4
        try? VNImageRequestHandler(cgImage: image).perform([hand])
        let hands = (hand.results ?? []).filter { $0.confidence > 0.6 }.count
        return (hands, hands > 0 || holdsPerson(image))
    }

    /// 두 사진이 같은 자리에서 찍은 것처럼 닮았는지. 장소가 다른 사진끼리 변하게 하면 상품이 녹는 것처럼 보인다.
    static func alike(_ a: CGImage, _ b: CGImage) -> Bool {
        func features(_ image: CGImage) -> VNFeaturePrintObservation? {
            let request = VNGenerateImageFeaturePrintRequest()
            try? VNImageRequestHandler(cgImage: image).perform([request])
            return request.results?.first
        }
        var distance: Float = 1
        guard let a = features(a), let b = features(b), (try? a.computeDistance(&distance, to: b)) != nil else { return false }
        return distance < 0.42
    }

    static func make(_ clips: [Clip], product: String, step: @escaping @Sendable (String) -> Void) async throws -> Made {
        var made = Made(clips: [])
        for clip in clips { made.clips.append(await kept["\(clip.key)\(clip.frames)"]) }
        let waiting = clips.indices.filter { made.clips[$0] == nil }
        guard !waiting.isEmpty else { return made }
        guard let script = Bundle.main.url(forResource: "video", withExtension: "py") else { throw AppError("앱 안에 동영상 도구가 없어요.") }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("seller-motion-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var keep = false
        defer { if !keep { try? FileManager.default.removeItem(at: root) } }

        struct Job: Codable { var prompt: String; var images: [String]; var width: Int; var height: Int; var frames: Int; var fps: Int; var seed: Int; var out: String }
        var jobs: [Job] = []
        for (n, i) in waiting.enumerated() {
            let clip = clips[i], size = size(clip.images[0])
            let files = try clip.images.enumerated().map { k, image -> String in
                let file = root.appendingPathComponent("\(n)-\(k).jpg")
                try image.jpeg(quality: 0.95)?.write(to: file)
                return file.path
            }
            jobs.append(Job(prompt: clip.text, images: clip.holds && files.count == 1 ? files + files : files, width: size.width, height: size.height, frames: clip.frames, fps: fps, seed: Int.random(in: 1...999_999), out: root.appendingPathComponent("\(n)").path))
        }
        let list = root.appendingPathComponent("jobs.json"), folders = jobs.map { URL(fileURLWithPath: $0.out) }
        try JSONEncoder().encode(jobs).write(to: list)
        func ready(_ name: String) -> [URL] { folders.filter { FileManager.default.fileExists(atPath: $0.appendingPathComponent(name).path) } }

        // 다 만든 장면부터 사이 그림을 채운다. 다음 장면을 만드는 동안 끝나므로 기다리는 시간이 줄어든다.
        let shots = folders.enumerated().map { n, folder in (0..<jobs[n].frames).map { folder.appendingPathComponent(String(format: "%04d.jpg", $0)) } }
        let filling = Task {
            var smooth: [Int: [URL]] = [:], left = Set(folders.indices)
            while !left.isEmpty, !Task.isCancelled {
                for n in left.sorted() {
                    if FileManager.default.fileExists(atPath: folders[n].appendingPathComponent("done").path) { smooth[n] = await Smoother.fill(shots[n], into: folders[n]) } else if !FileManager.default.fileExists(atPath: folders[n].appendingPathComponent("fail").path) { continue }
                    left.remove(n)
                }
                try? await Task.sleep(for: .milliseconds(300))
            }
            return smooth
        }
        defer { filling.cancel() }
        // 다 만들 때까지 몇 장면째인지 알려 준다.
        let watch = Task {
            while !Task.isCancelled {
                step("장면을 동영상으로 만들고 있어요 (\(min(jobs.count, ready("done").count + ready("fail").count + 1))/\(jobs.count))\n한 장면에 15초쯤 걸려요")
                try? await Task.sleep(for: .seconds(1))
            }
        }
        defer { watch.cancel() }
        do {
            let result = try await Tool.run(python, ["-B", script.path, engine.path, list.path], in: root, timeout: Settings.videoEngineTimeout, name: "동영상 엔진")
            if result.status != 0 { CommandLog.note("[동영상 엔진] \(result.errors.suffix(600))") }
        } catch is CancellationError { throw CancellationError() } catch { CommandLog.note("[동영상 엔진] \(error.localizedDescription)") }
        watch.cancel()

        var done = folders.indices.filter { FileManager.default.fileExists(atPath: folders[$0].appendingPathComponent("done").path) }
        var files: [Int: [URL]] = [:]
        for n in done { files[n] = shots[n] }
        // 손이 없던 사진에 손이 생기면 대개 뭉개져 있다. 맥이 바로 찾아서 뺀다.
        done.removeAll { n in
            let clip = clips[waiting[n]]
            guard clip.images.count == 1, !clip.people, let shot = files[n]!.first.flatMap(CGImage.load), people(shot).hands == 0 else { return false }
            let grown = [0.25, 0.42, 0.58, 0.75, 1].contains { CGImage.load(files[n]![Int(Double(files[n]!.count - 1) * $0)]).map { people($0).hands > 0 } ?? false }
            if grown { CommandLog.note("[동영상 탈락] \(waiting[n] + 1)번째: 사진에 없던 손이 생김") }
            return grown
        }
        step("동영상 속 상품이 실제와 같은지 확인하고 있어요")
        let bad = try await wrong(done.map { ($0, files[$0]!, clips[waiting[$0]].images.count > 1) }, product: product)
        // 만들다 멈춘 장면은 끝나지 않으므로 채우기를 멈추고, 못 채운 것만 마저 채운다.
        if done.count < folders.count { filling.cancel() }
        let filled = await filling.value
        for n in done where bad?[n] == nil {
            var smooth = filled[n] ?? []
            if smooth.count <= files[n]!.count { smooth = await Smoother.fill(files[n]!, into: folders[n]) }
            try Task.checkCancellation()
            made.clips[waiting[n]] = smooth
            await MainActor.run { kept["\(clips[waiting[n]].key)\(clips[waiting[n]].frames)"] = smooth }
            keep = true
        }
        made.checked = bad != nil
        return made
    }

    /// 상품이 뭉개지거나 다른 물건이 된 동영상의 번호와 까닭. 검사하지 못하면 nil.
    private static func wrong(_ clips: [(number: Int, files: [URL], changes: Bool)], product: String) async throws -> [Int: String]? {
        struct Reply: Codable { struct Item: Codable { var number: Int; var ok: Bool; var reason: String }; var items: [Item] }
        guard !clips.isEmpty else { return [:] }
        let sheets = clips.compactMap { sheet($0.files) }
        guard sheets.count == clips.count else { return nil }
        let prompt = """
        광고 영상에 쓸 짧은 동영상을 검사합니다. 첨부 이미지 한 장이 동영상 하나이고, 왼쪽부터 시간 순서대로 뽑은 화면 5개입니다. 명령 실행이나 파일 읽기는 하지 말고 바로 답하세요.
        상품: \(product)
        \(clips.enumerated().map { "\($0.offset + 1)번: \($0.element.changes ? "판매자가 등록한 사진(맨 왼쪽)에서 다른 등록 사진(맨 오른쪽)으로 변하는 장면. 두 사진의 색과 모양이 다른 것은 판매자가 보여 주려는 변화이므로 괜찮습니다. 가운데 화면 3개만 봅니다" : "맨 왼쪽 화면이 움직이는 장면")" }.joined(separator: "\n"))
        - 맨 왼쪽 화면은 이미 확인을 마쳤으므로 늘 맞습니다. 상품 설명과 달라 보여도 따지지 않습니다. 그 뒤 움직이는 동안 새로 생긴 문제만 봅니다.
        - ok: 새로 생긴 문제가 없으면 true.
        - 다음이면 false: 상품이 뭉개지거나 녹거나 다른 물건이 됨, 맨 왼쪽과 견주어 상품의 색, 무늬, 얼굴, 부품 수가 달라짐, 없던 글자나 로고가 생김, 사람의 얼굴, 입, 손가락이 조금이라도 일그러지거나 뭉개지거나 개수가 달라짐, 손이나 도구가 음식이나 상품과 녹아 붙음, 없던 손이나 사람이 나타남, 상품이 화면에서 거의 사라짐.
        - 카메라가 움직여 크기와 자리가 달라지거나 가장자리가 조금 잘린 것, 음식을 집어 먹어 줄어든 것, 김과 빛의 변화는 괜찮습니다.
        - reason: 까닭을 짧은 한 문장으로. number는 위의 번호. 하나도 빠뜨리지 마세요.
        """
        let schema = Schema.object([("items", Schema.array(Schema.object([("number", Schema.integer), ("ok", Schema.bool), ("reason", Schema.string)])))])
        do {
            let reply: Reply = try await CopyWriter.ask(prompt, schema: schema, photos: sheets)
            var bad: [Int: String] = [:]
            for item in reply.items where !item.ok && clips.indices.contains(item.number - 1) {
                bad[clips[item.number - 1].number] = item.reason
                CommandLog.note("[동영상 탈락] \(item.number)번: \(item.reason)")
            }
            return bad
        } catch is CancellationError { throw CancellationError() } catch { return nil }
    }

    private static func sheet(_ files: [URL]) -> CGImage? {
        let shots = (0..<5).compactMap { CGImage.load(files[$0 * (files.count - 1) / 4])?.scaled(maxSide: 420) }
        guard shots.count == 5, let ctx = CGContext(data: nil, width: shots[0].width * 5, height: shots[0].height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        for (i, shot) in shots.enumerated() { ctx.draw(shot, in: CGRect(x: i * shot.width, y: 0, width: shot.width, height: shot.height)) }
        return ctx.makeImage()
    }

    /// 모델이 받는 크기는 32의 배수다.
    private static func size(_ image: CGImage) -> (width: Int, height: Int) {
        let ratio = Double(image.width) / Double(image.height)
        func fit(_ side: Double) -> Int { max(256, Int((side / 32).rounded()) * 32) }
        return (fit((area * ratio).squareRoot()), fit((area / ratio).squareRoot()))
    }
}

extension ShortsCopy.Scene {
    /// 동영상 모델에 보낼 말. `steps`는 몇 번째 사진부터 몇 번째 사진까지인지다.
    /// 새 그림 대신 등록한 사진으로 채운 장면(`filled`)에는 그 그림에 맞춘 움직임을 쓰지 않는다. 사진에 없는 손이나 물건이 생긴다.
    /// 사람이나 손이 보이는 장면(`people`)은 손과 입을 크게 움직이면 일그러지므로, 자세를 지키고 숨 쉬듯 조금만 움직인다.
    func motionText(_ steps: [Int], filled: Bool, people: Bool) -> (text: String, holds: Bool) {
        if people, steps.count == 1 {
            let life = does == .eat ? "The person holds the bite at the lips with a soft smile, blinks and breathes gently. Thin steam rises slowly." : "The person blinks and breathes gently, soft light moves slowly in the background."
            return ("\(life) The hands keep the same grip and the same place, the fingers do not move. The product stays still and keeps its exact shape, colors and markings. Locked-off static camera. Realistic, calm, natural light.", true)
        }
        let camera = switch guide?.move {
        case "in": "The camera slowly moves closer."
        case "out": "The camera slowly pulls back."
        case "left", "right", "up", "down": "The camera slowly glides \(guide!.move)."
        default: "The camera is almost still."
        }
        // 사람이 안 보이는 사진에 손의 움직임을 부탁하면 뭉개진 손이 생긴다.
        let hands = #"(?i)\b(hands?|fingers?|adult|person|people|man|woman|chopsticks|fork|spoon)\b"#
        let words = filled ? [] : steps.compactMap { n in (motions ?? []).indices.contains(n) ? motions![n].trimmed : nil }
            .filter { (text: String) -> Bool in !text.isEmpty && text.range(of: hands, options: String.CompareOptions.regularExpression) == nil }
        let action = words.isEmpty ? "Subtle natural movement of light and air around the product, the product itself stays still" : words.joined(separator: ". Then ")
        return ("\(action). \(camera) The product keeps its exact shape, colors and markings. Realistic product commercial, natural light, smooth continuous motion.", words.isEmpty && steps.count == 1)
    }
}
