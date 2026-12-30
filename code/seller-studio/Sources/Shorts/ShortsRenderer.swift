import AppKit
import AVFoundation

/// 사진과 문구로 1080x1920 세로 영상을 만든다. 색, 글씨, 배치, 움직임은 상품마다 다르다.
enum ShortsRenderer {
    static let width = 1080, height = 1920, fps = 30
    static let transition = 0.45
    static let W = CGFloat(width), H = CGFloat(height)

    /// 이미지가 들어가는 구성과 알맞은 가로세로 비율.
    static let imageLayouts: [String: CGFloat] = ["full": 0.5625, "bottom": 0.5625, "sticker": 0.5625, "split": 1, "card": 0.8, "circle": 1]
    static let layouts = ["full", "bottom", "sticker", "split", "card", "circle", "type", "band"]

    /// 앱 버튼에 가리지 않는 글자 영역. y는 위에서부터 잰 값.
    static let textX: CGFloat = 80, textWidth: CGFloat = 860, safeTop: CGFloat = 220, safeBottom: CGFloat = 1510

    /// 영상 전체에 쓰는 모양.
    struct Look {
        let page: RGB, accent: RGB, pop: RGB
        let type: String, shape: String, motion: String
        let seed: Int
        var radius: CGFloat { shape == "sharp" ? 0 : shape == "round" ? 64 : 28 }
        var font: String {
            switch type {
            case "elegant": "AppleMyungjo"
            case "modern": "AppleSDGothicNeo-SemiBold"
            case "friendly": "AppleSDGothicNeo-ExtraBold"
            default: "AppleSDGothicNeo-Heavy"
            }
        }
        /// 강조한 낱말에 색 상자를 까는지, 색만 바꾸는지.
        var boxed: Bool { type == "impact" || type == "friendly" }
    }

    /// 따로 움직이는 글자 조각.
    struct Piece {
        let image: CGImage
        let frame: CGRect          // 위에서부터 잰 좌표
        let delay: Double
        var angle: CGFloat = 0
        var still = false
    }

    enum Mask { case none, rounded(CGFloat), circle, slant }
    enum Cut { case none, fade }

    /// 사진 위 글자가 잘 보이게 까는 막. solid는 화면 끝에서부터 진하기를 그대로 유지할 길이다.
    struct Veil { let bottom: Bool, light: Bool, strength: CGFloat, solid: CGFloat? }

    struct Scene {
        let start: Double, duration: Double
        let background: RGB
        var footage: Footage?
        let frame: CGRect          // 사진 자리. 위에서부터 잰 좌표
        let mask: Mask
        /// 멈춘 사진에 다가가는 정도. 음수면 멀어진다.
        let push: CGFloat
        let veil: Veil?
        let pieces: [Piece]
        let ribbons: [(CGImage, RGB)]
        let cut: Cut
    }

    static func render(copy: ShortsCopy, images: [String: Asset], voice: Voice?, music: Bool, motion: Bool,
                       to url: URL, step: @escaping @Sendable (String) -> Void, progress: @escaping @Sendable (Double) -> Void) async throws -> (moved: Bool, notes: [String]) {
        let speak = { try await Audio.speak(copy.scenes.map { voice == nil ? "" : $0.narration }, voice: voice ?? Voice()) }
        let voices = voice == nil ? try await speak() : try await WorkLog.step("광고 음성 녹음", speak)
        let d = copy.design
        let accent = RGB(hex: d.accent) ?? .ink
        let look = Look(page: RGB(hex: d.background) ?? .white, accent: accent, pop: RGB(hex: d.pop) ?? accent.mixed(.white, 0.7),
                        type: d.type, shape: d.shape, motion: d.motion, seed: copy.productName.unicodeScalars.reduce(0) { $0 + Int($1.value) })
        var scenes: [Scene] = [], builds: [(Bool) throws -> Scene] = [], tracks: [(at: Double, samples: [Float])] = [], moving: [Int] = []
        var time = 0.0
        for (i, scene) in copy.scenes.enumerated() {
            let reading = min(4.2, max(2.2, 1.3 + Double(scene.caption.count + scene.sub.count) * 0.08))
            let isLast = i == copy.scenes.count - 1
            var duration = max(reading, Double(voices[i].count) / Audio.rate + 0.55) + (isLast ? 1.1 : 0)
            if let guide = scene.guide { duration = guide.seconds * stretch(copy.scenes, voices, at: i) }
            let shown = (0..<PhotoUse.perScene).compactMap { images[ShortsCopy.key(i, $0)] }
            // 실제 사람이 찍힌 등록 사진은 멈춘 채로 둔다.
            let moves = motion && !shown.isEmpty && !shown.contains { !$0.staged && Motion.holdsPerson($0.image) }
            duration = max(duration, moves && shown.count > 1 && scene.guide == nil ? Double(shown.count) * Motion.shortest : Double(shown.count) * Footage.shortest)
            let start = time, length = duration
            let build = { (moving: Bool) in try makeScene(scene, copy: copy, assets: shown, voiced: !voices[i].isEmpty, index: i, isLast: isLast, moving: moving, look: look, start: start, duration: length) }
            scenes.append(try build(moves))
            builds.append(build)
            if moves { moving.append(i) }
            tracks.append((time + 0.3, voices[i]))
            time += duration
        }
        let audio = Audio.mix(seconds: time, voices: tracks, music: music, mood: d.type)
        var notes: [String] = [], partly = 0
        /// 장면 하나에 필요한 동영상. 이어서 변하게 하면 사진 사이마다, 아니면 사진마다 하나다.
        func clips(_ i: Int, joined: Bool) -> [Motion.Clip] {
            guard let photos = scenes[i].footage?.photos else { return [] }
            let filled = (copy.scenes[i].photos ?? []).isEmpty && images[ShortsCopy.key(i, 0)]?.staged == false
            let lists = joined ? (0..<photos.count - 1).map { [$0, $0 + 1] } : photos.indices.map { [$0] }
            // 사진이 여러 장이면 다음 사진과 겹치는 만큼 더 필요하다.
            let seconds = (scenes[i].duration + transition) / Double(lists.count) + (joined || lists.count == 1 ? 0 : Footage.blend)
            return lists.map { steps in
                let people = Motion.people(photos[steps[0]]).any
                let (text, holds) = copy.scenes[i].motionText(steps, filled: filled, people: people), ids = steps.compactMap { images[ShortsCopy.key(i, $0)]?.id.uuidString }
                return Motion.Clip(images: steps.map { photos[$0] }, text: text, key: "\(ids)\(scenes[i].footage!.size)\(text)", people: people, holds: holds, seconds: seconds)
            }
        }
        /// 동영상을 만들어 장면에 넣고, 넣지 못한 장면을 돌려준다.
        func fill(_ wanted: [(scene: Int, joined: Bool)], again: Bool = false) async throws -> [Int] {
            let lists = wanted.map { clips($0.scene, joined: $0.joined) }
            guard !lists.joined().isEmpty else { return [] }
            let made = try await WorkLog.step("장면 \(wanted.count)개 \(again ? "다시 " : "")동영상으로 만들기") { try await Motion.make(Array(lists.joined()), product: copy.productEnglish ?? copy.productName, step: step) }
            if !made.checked { notes = ["\(Motion.mark)상품이 실제와 같은지 AI가 검사하지 못했어요. 올리기 전에 꼭 확인해 주세요."] }
            var rest = made.clips[...], failed: [Int] = []
            for (want, list) in zip(wanted, lists) {
                let own = Array(rest.prefix(list.count)), done = own.compactMap { $0 }.count
                rest = rest.dropFirst(list.count)
                // 사진마다 따로 움직이는 장면은 만들지 못한 사진만 멈춰 둔다.
                if done == 0 || want.joined && done < list.count { failed.append(want.scene); continue }
                if done < list.count { partly += 1 }
                scenes[want.scene].footage?.clips = own.map { $0 ?? [] }
                scenes[want.scene].footage?.lengths = list.map(\.length)
                scenes[want.scene].footage?.joined = want.joined
                scenes[want.scene].footage?.calm = !want.joined && list.allSatisfy(\.holds)
            }
            return failed
        }
        let plans = moving.map { i in (scene: i, joined: zip(scenes[i].footage?.photos ?? [], (scenes[i].footage?.photos ?? []).dropFirst()).map(Motion.alike).reduce((scenes[i].footage?.photos.count ?? 0) > 1) { $0 && $1 }) }
        var failed = try await fill(plans)
        // 이어서 변하는 동영상이 어색하면 사진마다 따로 움직이게 한다.
        let again = plans.filter { $0.joined && failed.contains($0.scene) }.map { (scene: $0.scene, joined: false) }
        failed = failed.filter { i in !again.contains { $0.scene == i } } + (try await fill(again, again: true))
        // 동영상을 쓰지 못한 장면은 멈춘 사진과 그에 맞는 안내로 다시 준비한다.
        for i in failed { scenes[i] = try builds[i](false) }
        if failed.count + partly > 0 { notes.append("\(Motion.mark)\(moving.count)장면 중 \(failed.count + partly)장면은 만들지 못했거나 상품이 달라 보여서, 전부나 일부를 멈춘 사진으로 넣었어요.") }
        progress(0)
        try await WorkLog.step("영상 만들기") { try await write(scenes: scenes, look: look, seconds: time, audio: audio, to: url, progress: progress) }
        return (scenes.contains { $0.footage?.moves == true }, notes)
    }

    /// 참고영상의 장면 길이를 지키되, 한 문장이 덮는 장면들보다 음성이 길면 그 장면들만 같은 비율로 늘린다.
    private static func stretch(_ scenes: [ShortsCopy.Scene], _ voices: [[Float]], at i: Int) -> Double {
        guard let first = (0...i).last(where: { !voices[$0].isEmpty }) else { return 1 }
        let end = (i + 1..<scenes.count).first { !voices[$0].isEmpty } ?? scenes.count
        let room = scenes[first..<end].reduce(0) { $0 + ($1.guide?.seconds ?? 0) }
        return max(1, (Double(voices[first].count) / Audio.rate + (end == scenes.count ? 0.8 : 0.4)) / max(0.1, room))
    }
}
