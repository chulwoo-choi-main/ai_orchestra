import CoreGraphics
import Foundation

/// 숏폼 장면의 사진을 동영상으로 만든다(LTX-Video 2B). 사진이 두 장이면 첫 사진에서 다음 사진으로 변한다.
enum Motion {
    /// 만들 동영상 하나. `seconds`는 화면에 보일 길이라, 보이지 않을 그림은 만들지 않는다. 가장 길면 약 4초다. `people`은 첫 사진에 사람이나 손이 보이는지다.
    /// `holds`는 끝도 처음 사진으로 묶을지다. 사람이 있거나 따로 시킨 움직임이 없을 때 켜서, 손이 일그러지거나 상품이 돌거나 얼룩이 생기지 않게 한다.
    /// `acts`는 사람이 상품을 쓰는 동작인지다. 두 사진은 그 동작의 처음과 끝이다.
    struct Clip { let images: [CGImage]; let text: String; let key: String; var people = false; var holds = false; var acts = false; var seconds = Motion.seconds
        /// 화면 위에 그대로 얹을, 사진에서 오린 상품.
        var product: CGImage?
        /// 모델은 8의 배수에 1을 더한 장수만 만든다. 너무 짧으면 움직임이 급해져서 2초쯤은 만든다.
        var frames: Int { min(Motion.frames, max(25, Int((seconds * Double(Motion.fps) / 8).rounded(.up)) * 8 + 1)) }
        /// 만든 동영상을 기억할 때 쓰는 이름.
        var name: String { "\(key)\(frames)" }
        /// 만들어지는 동영상의 길이(초).
        var length: Double { Double(frames) / Double(Motion.fps) }
    }
    /// `clips`는 부탁한 순서대로이고, 쓰지 못한 것은 nil이다.
    struct Made { var clips: [[URL]?]; var checked = true }

    static let frames = 49, fps = 12
    static let seconds = 4.0
    /// 사진이 바뀌는 동영상 하나를 보여 주는 가장 짧은 시간(초).
    static let shortest = 2.2
    /// 판매자에게 알리는 말의 머리. 다시 만들 때 전의 알림을 지우는 데 쓴다.
    static let mark = "동영상 장면: "

    static var engine: URL { Settings.videoEngine }
    static var python: URL { engine.appendingPathComponent("env/bin/python") }
    static var isInstalled: Bool {
        AppFolder.isWhole(engine) && FileManager.default.isExecutableFile(atPath: python.path) && ["model", "config", "text"].allSatisfy { FileManager.default.fileExists(atPath: engine.appendingPathComponent($0).path) }
    }

    /// 만든 동영상을 앱이 켜져 있는 동안 기억한다. 문구만 고쳐 다시 만들 때 새로 만들지 않는다.
    @MainActor private static var kept: [String: [URL]] = [:]

    /// 동영상을 만들고, 매끄럽게 하고, 상품이 그대로인지 검사한다.
    static func make(_ clips: [Clip], product: String, step: @escaping @Sendable (String) -> Void) async throws -> Made {
        var made = Made(clips: [])
        for clip in clips { made.clips.append(await kept[clip.name]) }
        let waiting = clips.indices.filter { made.clips[$0] == nil }
        guard !waiting.isEmpty else { return made }
        let batch = try MotionBatch(waiting.map { clips[$0] })
        var keep = false
        defer { if !keep { batch.remove() } }

        let filling = batch.smooth()
        defer { filling.cancel() }
        try await batch.run(step)
        let done = batch.finished.filter { n in
            let grown = grewHand(batch.clips[n], batch.files[n])
            if grown { CommandLog.note("[동영상 탈락] \(waiting[n] + 1)번째: 사진에 없던 손이 생김") }
            let talking = !grown && isTalking(batch.clips[n], batch.files[n])
            if talking { CommandLog.note("[동영상 탈락] \(waiting[n] + 1)번째: 사람이 말하는 것처럼 보임") }
            let intruded = hasIntruder(batch.clips[n], batch.files[n])
            if intruded { CommandLog.note("[동영상 탈락] \(waiting[n] + 1)번째: 배경에 없던 물건이 생김") }
            return !grown && !talking && !intruded
        }
        step("동영상 속 상품이 실제와 같은지 확인하고 있어요")
        let bad = try await wrong(done.map { ($0, batch.files[$0], batch.clips[$0]) }, product: product)
        // 만들다 멈춘 장면은 끝나지 않으므로 채우기를 멈추고, 못 채운 것만 마저 채운다.
        if !batch.isOver { filling.cancel() }
        let filled = await filling.value
        for n in done where bad?[n] == nil {
            let early = filled[n] ?? [], smooth = early.count > batch.files[n].count ? early : await Smoother.fill(batch.files[n], into: batch.folders[n])
            try Task.checkCancellation()
            made.clips[waiting[n]] = smooth
            await MainActor.run { kept[batch.clips[n].name] = smooth }
            keep = true
        }
        made.checked = bad != nil
        return made
    }

    /// 모델이 받는 크기는 32의 배수다.
    static func size(_ image: CGImage, people: Bool = false) -> (width: Int, height: Int) {
        // 얼굴은 작게 만들면 눈과 입이 뭉개진다.
        let area = Double(people ? Settings.videoPeoplePixels : Settings.videoPixels), ratio = Double(image.width) / Double(image.height)
        func fit(_ side: Double) -> Int { max(256, Int((side / 32).rounded()) * 32) }
        return (fit((area * ratio).squareRoot()), fit((area / ratio).squareRoot()))
    }
}
