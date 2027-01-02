import CoreGraphics
import Foundation

/// 이 맥에 설치한 이미지 모델(FLUX.2 klein). 사용 한도가 없고 이 맥 안에서만 만든다. `install-image.sh`가 설치한다.
enum ImageEngine {
    struct Job { let scene: String; let space: String; let width: Int; let height: Int; var item: CopyWriter.Look.Item?; var spare = 0; var part: PhotoPart?; var action: Action?; var dark = false; var person: ShootPerson?
        /// 사람을 넣지 않기로 정한 제품 이미지인지. 장면의 낱말만 보고 사람을 그리지 않는다.
        var empty = false
        /// 글자가 인쇄된 상품. 있으면 상품은 그리지 않고 배경만 그린다.
        var printed: PrintedProduct.Stage?
    }

    private static var python: URL { Settings.imageEngine.appendingPathComponent("env/bin/python") }
    private static var model: URL { Settings.imageEngine.appendingPathComponent("model") }

    static var isInstalled: Bool {
        AppFolder.isWhole(Settings.imageEngine) && FileManager.default.isExecutableFile(atPath: python.path)
            && ["transformer/1.safetensors", "text_encoder/1.safetensors", "vae/0.safetensors"].allSatisfy { FileManager.default.fileExists(atPath: model.appendingPathComponent($0).path) }
    }

    /// 한 장에 메모리를 7GB쯤 쓰므로 숏폼과 상세페이지를 함께 만들어도 한 번에 하나만 돌린다.
    private actor Gate {
        private var busy = false
        func enter() async throws {
            while busy { try await Task.sleep(for: .seconds(1)) }
            busy = true
        }
        func leave() { busy = false }
    }
    private static let gate = Gate()

    /// 켜 둔 이미지 모델. 장면을 하나씩 맡기고 다 그린 것부터 받는다. 모델을 읽는 시간이 한 번만 든다.
    actor Painter {
        private let dir: URL, photos: [CGImage]
        private var saved: [CopyWriter.Look.Item?: [String]] = [:]
        private var count = 0, stopped: String?

        fileprivate init(dir: URL, photos: [CGImage]) { self.dir = dir; self.photos = photos }
        fileprivate func stop(_ reason: String) { stopped = reason }

        /// 참고 사진. 여러 상품이 찍힌 사진이면 그릴 상품 하나만 잘라 준다. 함께 넣으면 서로 섞여 없는 상품이 된다.
        private func references(_ job: Job) throws -> [String] {
            // 모델은 참고 사진의 구도를 따라 그린다. 가까이 찍은 장면은 그 부분만 잘라 주어야 가까이 그린다.
            let item = job.part.map { CopyWriter.Look.Item(text: "", photo: $0.photo, box: $0.box) } ?? job.item
            if let paths = saved[item] { return paths }
            let crops: [CGImage?] = item.map { [ImageEngine.crop(photos[$0.photo], to: $0.box)] } ?? photos.prefix(2).map { photo in
                photo.productCropped(CGFloat(photo.width) / CGFloat(photo.height), closest: 0.6)
            }
            let paths = try crops.enumerated().compactMap { i, crop -> String? in
                guard let data = crop?.scaled(maxSide: CGFloat(i == 0 ? Settings.referenceSize : Settings.secondReferenceSize))?.jpeg(quality: 0.95) else { return nil }
                let url = dir.appendingPathComponent("product\(saved.count)-\(i + 1).jpg")
                try data.write(to: url)
                return url.path
            }
            saved[item] = paths
            return paths
        }

        /// 엔진에 맡기는 일. `boxes`가 있으면 그 자리만 새로 그린다.
        private struct Work: Encodable {
            let prompt: String, width: Int, height: Int, references: [String]
            var boxes: [[Double]]?
            /// 흰 자리는 참고 사진 그대로 두게 하는 그림의 경로.
            var keep: String?
            /// 상품 자리를 처음 몇 단계까지만 지킬지. 없으면 끝까지 지킨다.
            var hold: Int?
            var seed = Int.random(in: 1...999_999)
            /// 그리는 횟수. 없으면 `settings.env`의 `IMAGE_STEPS`번 그린다.
            var steps: Int?
        }

        private func send(_ work: Work) throws -> Int {
            var work = work
            if work.prompt.contains(#/(?i)\b(person|woman|man|girl|boy|hands?|fingers?)\b/#) { work.steps = Settings.imagePeopleSteps }
            try JSONEncoder().encode(work).write(to: dir.appendingPathComponent("\(count).json"), options: .atomic)
            count += 1
            return count - 1
        }

        /// 그릴 차례에 넣고 번호를 돌려준다.
        func add(_ job: Job, prompt: String) throws -> Int {
            try send(Work(prompt: prompt, width: job.width, height: job.height, references: try references(job)))
        }

        /// 상품을 놓아 둔 그림(`stage`)에서 배경만 새로 그리게 한다. `cover`는 상품 자리가 흰 그림이다. 두 그림과 그릴 그림의 크기는 모두 같다.
        /// 상품은 `hold`단계까지만 제자리에 붙들고, 그 뒤에는 장면의 빛을 받게 함께 그린다. 끝까지 붙들면 사진관 조명이 그대로 남아 오려 붙인 것처럼 보인다.
        /// 횟수가 적으면 상품이 빛을 받을 틈이 없으므로, 빠르게 만들 때(`quick`)가 아니면 사람을 그릴 때만큼 그린다.
        func add(stage: CGImage, cover: CGImage, prompt: String, hold: Int, quick: Bool = false) throws -> Int {
            let url = dir.appendingPathComponent("stage\(count).jpg"), keep = dir.appendingPathComponent("cover\(count).jpg")
            try stage.jpeg(quality: 0.97)?.write(to: url)
            try cover.jpeg(quality: 1)?.write(to: keep)
            return try send(Work(prompt: prompt, width: stage.width, height: stage.height, references: [url.path], keep: keep.path, hold: hold, steps: quick ? nil : Settings.imagePeopleSteps))
        }

        /// 그린 이미지(`ending`)에서 사람의 동작만 바꾼 다음 순간을 그리게 한다. `cover`가 있으면 그 자리의 상품은 그대로 둔다.
        func add(ending image: CGImage, cover: CGImage?, job: Job, prompt: String) throws -> Int {
            let url = dir.appendingPathComponent("start\(count).jpg"), keep = dir.appendingPathComponent("cover\(count).jpg")
            let first = image.width == job.width && image.height == job.height ? image : image.resized(to: CGSize(width: job.width, height: job.height)) ?? image
            try first.jpeg(quality: 0.97)?.write(to: url)
            try cover?.jpeg(quality: 1)?.write(to: keep)
            let product = cover == nil ? Array(try references(job).prefix(1)) : []
            return try send(Work(prompt: prompt, width: job.width, height: job.height, references: [url.path] + product, keep: cover == nil ? nil : keep.path))
        }

        /// 사진에서 `boxes`(왼쪽 위가 0, 오른쪽 아래가 1) 자리만 새로 그리게 한다. 나머지는 원본 그대로 돌려받는다.
        func add(patch photo: CGImage, boxes: [CGRect], prompt: String) throws -> Int {
            let w = Double(photo.width), h = Double(photo.height), scale = min(1.25, (512_000 / (w * h)).squareRoot())
            func side(_ length: Double) -> Int { max(256, Int((length * scale / 16).rounded()) * 16) }
            let url = dir.appendingPathComponent("patch\(count).jpg")
            try photo.jpeg(quality: 1)?.write(to: url)
            return try send(Work(prompt: prompt, width: side(w), height: side(h), references: [url.path], boxes: boxes.map { [$0.minX, $0.minY, $0.maxX, $0.maxY] }))
        }

        /// 다 그릴 때까지 기다린다. 만들지 못한 장면은 nil이다.
        func image(_ number: Int) async throws -> CGImage? {
            let file = dir.appendingPathComponent("\(number).jpg"), failed = dir.appendingPathComponent("\(number).fail")
            while true {
                if FileManager.default.fileExists(atPath: file.path) {
                    LocalAI.image.add(1)
                    return Photo.load(file)?.image
                }
                if FileManager.default.fileExists(atPath: failed.path) { return nil }
                if let stopped { throw AppError("이 맥에서 이미지를 만들지 못했어요. 다른 앱을 닫고 다시 시도해 주세요. (\(stopped))") }
                try await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    /// 모델을 켜고 `body`가 끝나면 끈다.
    static func open<T: Sendable>(photos: [CGImage], _ body: @escaping @Sendable (Painter) async throws -> T) async throws -> T {
        guard let script = Bundle.main.url(forResource: "image", withExtension: "py") else { throw AppError("이미지 엔진 파일이 앱에 없어요. 앱을 다시 빌드해 주세요.") }
        try await gate.enter()
        do {
            let value = try await Tool.withFolder { dir in
                let painter = Painter(dir: dir, photos: photos)
                let engine = Task {
                    do {
                        let result = try await Tool.run(python, [script.path, model.path, dir.path], in: dir, timeout: Settings.imageEngineTimeout, name: "이미지 엔진")
                        await painter.stop(String(result.errors.trimmed.suffix(160)))
                    } catch { await painter.stop(error.localizedDescription) }
                }
                // 작업 폴더를 지우기 전에 모델이 꺼지기를 기다린다.
                do {
                    let value = try await body(painter)
                    engine.cancel()
                    await engine.value
                    return value
                } catch {
                    engine.cancel()
                    await engine.value
                    throw error
                }
            }
            await gate.leave()
            return value
        } catch {
            await gate.leave()
            throw error
        }
    }
}
