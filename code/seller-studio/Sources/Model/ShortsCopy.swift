import CoreGraphics
import Foundation

struct ShortsCopy: Codable, Sendable {
    /// 상품마다 달라지는 모양과 움직임.
    struct Design: Codable {
        var concept: String
        var background: String, accent: String, pop: String
        var type: String
        var shape: String
        var motion: String
    }
    /// 참고영상에서 가져온 장면 길이(초), 카메라 움직임, 겹침 없이 바로 바뀌는지, 상품과의 거리(whole, close, part), 음성 글자 수.
    struct Guide: Codable { var seconds: Double; var move: String; var hard: Bool; var distance: String; var part: PhotoPart?; var voice: Int }
    /// 장면 하나. `visual`은 이 장면의 말에 맞춰 새로 만들 이미지의 장면이다. 글자만 나오는 장면은 비워 둔다.
    /// `detail`은 자막 아래에 작게 보여 줄 구체적인 정보다.
    struct Scene: Codable {
        var layout: String; var label: String; var caption: String; var detail: String?; var narration: String; var visual: String
        /// 참고영상을 따라 만들 때만 있다.
        var guide: Guide?
        /// 쓰는 모습(use), 먹는 모습(eat). 그 밖에는 none이거나 없다.
        var action: String?
        /// 이 장면에 차례대로 이어 보여 줄 등록 사진 번호(1부터). 비어 있으면 새로 그린다.
        var photos: [Int]?
        /// 이 장면이 동영상으로 움직이는 모습(영어). 등록한 사진이 여러 장이면 사진마다 하나씩이다.
        var motions: [String]?
        /// 사람이 쓰는 영상에서 동작을 시작하는 모습과 마친 모습(영어).
        var start: String?, end: String?
        var shows: Bool { !(photos ?? []).isEmpty }
        var does: Action? { action.flatMap(Action.init) }
        var sub: String { get { detail ?? "" } set { detail = newValue } }
    }
    /// 사람이 쓰는 영상에 나오는 사람. 다른 영상에는 없다.
    var person: LivePerson?
    var productName: String
    var design: Design
    var scenes: [Scene]
    /// 이미지 모델에 보낼 영어 상품 설명
    var productEnglish: String?
    var youtubeTitle: String
    var youtubeDescription: String
    var instagramCaption: String
    var hashtags: [String]
    var checkItems: [String]
    /// 판매자에게 보여 주는 구성과 그 까닭.
    var strategy: [String]?

    var tagLine: String {
        hashtags.map { "#" + $0.replacingOccurrences(of: "#", with: "").replacingOccurrences(of: " ", with: "") }
            .filter { $0.count > 1 }.joined(separator: " ")
    }
    var signature: String { "첫 장면 \(scenes.first?.layout ?? ""), 글씨 \(design.type), 움직임 \(design.motion), 강조색 \(design.accent), 구성 \(scenes.map(\.layout).joined(separator: ">"))" }

    /// 상품을 쓰거나 먹는 이미지 장면의 수.
    var actions: Int { scenes.filter { $0.does != nil && ShortsRenderer.imageLayouts[$0.layout] != nil }.count }
    /// 참고영상의 구성을 따르는지.
    var follows: Bool { scenes.contains { $0.guide != nil } }

    private func text(_ s: Scene) -> String { "\(s.caption) \(s.sub) \(s.narration)".replacingOccurrences(of: "*", with: "") }

    /// 새로 그릴 이미지 목록. 열쇠는 장면 번호(0부터)이고, 등록한 사진을 쓰는 장면은 뺀다.
    var shots: [Shot] {
        scenes.enumerated().compactMap { i, s in
            guard !s.shows, let ratio = ShortsRenderer.imageLayouts[s.layout] else { return nil }
            if let person, s.isLive, s.guide?.part == nil {
                let place = ratio < 0.6 ? "Vertical frame, camera a few steps back, the person seen from the head to the hips. The head begins about one quarter of the way down, with the same place softly blurred above it. \(s.isOnShoulder ? "The product hangs at the side of the body under that one shoulder, its straps lie together over the same shoulder and do not cross the chest, nothing hangs around the neck. The whole product is inside the frame" : "The whole product is inside the frame with its complete front turned to the camera"), nothing is cut off by the frame edges." : "The whole head, both shoulders and both hands of the person and the whole product are inside the frame, nothing is cut off by the frame edges."
                // 책상이 몸을 가로지르거나 손이 셋이 되는 일이 있다. 쓰지 않는 손을 화면 밖에 두라고 하면 손목에서 잘린 것처럼 그린다.
                let space = "\(place) Any table stands in front of the person and hides the body below it completely. Only two hands in the whole picture."
                return Shot(key: "\(i)", scene: s.visual, text: text(s), ratio: ratio, space: space, action: s.does, person: person.doing(s.start ?? ""), ending: s.end)
            }
            // 참고영상을 따를 때는 구도가 장면에 이미 적혀 있으므로, 얼마나 가까이 찍는지만 분명히 한다.
            if let guide = s.guide { return Shot(key: "\(i)", scene: s.visual, text: text(s), ratio: ratio, space: guide.space, fixed: true, part: guide.part, action: s.does) }
            // 모서리가 둥근 디자인의 마지막 장면은 이미지를 동그랗게 자른다.
            let isRound = s.layout == "circle" || (i == scenes.count - 1 && design.shape == "round")
            let space = switch isRound ? "circle" : s.layout {
            case "full": "Product large in the center and lower part, plain simple background in the upper third."
            case "bottom", "sticker": "Product large in the center and upper part, plain simple surface in the lower third."
            case "circle": "Product large and exactly centered with some background on every side, the scene fills the whole square picture."
            default: "Product large as the hero, fully inside the frame."
            }
            return Shot(key: "\(i)", scene: s.visual, text: text(s), ratio: isRound ? 1 : ratio, space: space, action: s.does)
        }
    }

    /// 음성이 장면에 비해 긴 곳. 조금 긴 것은 장면을 늘려 읽는다.
    var tooLong: [Int] { scenes.indices.filter { i in scenes[i].guide.map { scenes[i].narration.count > $0.voice + 4 } ?? false } }

    /// 사실 확인에서 할 말이 모두 지워진 장면을 뺀다. 이미지는 장면 번호로 찾으므로 번호도 함께 옮긴다.
    mutating func dropSilent(_ images: inout [String: Asset]) {
        // 참고영상을 따를 때는 음성 없이 이어지는 짧은 장면이 있고, 장면 수도 그대로 두어야 한다.
        if follows { return }
        let kept = scenes.indices.filter { !scenes[$0].narration.trimmed.isEmpty || scenes[$0].shows }
        guard kept.count >= 4, kept.count < scenes.count else { return }
        keep(kept, &images)
    }

    /// 이 장면에 이어 보여 줄 수 있는 이미지 수.
    func steps(_ scene: Int) -> Int { max(PhotoUse.perScene, scenes[scene].photos?.count ?? 0) }

    /// 이 번호의 장면만 남기고 이미지의 열쇠도 새 번호로 옮긴다.
    mutating func keep(_ kept: [Int], _ images: inout [String: Asset]) {
        images = Dictionary(uniqueKeysWithValues: kept.enumerated().flatMap { new, old in
            (0..<steps(old)).compactMap { step in images[Self.key(old, step)].map { (Self.key(new, step), $0) } }
        })
        scenes = kept.map { scenes[$0] }
    }

    mutating func putWordsOnTop() { for i in scenes.indices where ["bottom", "sticker"].contains(scenes[i].layout) && !scenes[i].shows { scenes[i].layout = "full" } }

    /// 판매 문구를 모두 같은 방법으로 바꾼다.
    mutating func rewrite(_ f: (_ kind: String, _ text: String) -> String) {
        for i in scenes.indices { scenes[i].label = f("작은 말", scenes[i].label); scenes[i].caption = f("자막", scenes[i].caption); scenes[i].sub = f("작은 설명", scenes[i].sub); scenes[i].narration = f("음성", scenes[i].narration) }
        youtubeTitle = f("영상 제목", youtubeTitle); youtubeDescription = f("올릴 글", youtubeDescription); instagramCaption = f("올릴 글", instagramCaption); hashtags = hashtags.map { f("해시태그", $0) }
    }

    /// 건강기능식품이면 올릴 글 끝에 의약품이 아니라는 안내를 붙인다.
    mutating func addDisclaimer() {
        for path in [\ShortsCopy.youtubeDescription, \.instagramCaption] where !self[keyPath: path].contains(HealthFood.disclaimer) { self[keyPath: path] += "\n\n" + HealthFood.disclaimer }
    }

    var youtubeText: String { "\(youtubeTitle)\n\n\(youtubeDescription)\n\n\(tagLine)" }
    var instagramText: String { "\(instagramCaption)\n\n\(tagLine)" }
}

extension ShortsCopy.Guide {
    /// 이미지 모델에 알려 줄 카메라 거리.
    var space: String {
        switch distance {
        case "part": "Extreme close-up macro shot, the camera only a few centimeters away: this one part alone fills the entire frame, the rest of the product is cut off outside the frame."
        case "close": "Tight close-up shot: the product is larger than the picture, it fills the whole frame and its outer edges are cut off by the frame."
        default: "The whole product is inside the frame."
        }
    }
}
