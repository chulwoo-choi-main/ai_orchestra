import CoreGraphics
import Foundation

struct DetailCopy: Codable, Sendable {
    struct Spec: Codable { var label: String; var value: String }
    struct FAQ: Codable { var question: String; var answer: String }
    /// 상품마다 달라지는 모양.
    struct Design: Codable {
        var concept: String
        var background: String, surface: String, accent: String, pop: String
        var type: String
        var shape: String
        var hero: String
        /// 이야기 순서의 이름(`DetailPlan.stories`).
        var story: String?
        var look: Look?
        /// 양식의 이름(`DetailFormat`). 없으면 예전 모양으로 그린다.
        var format: String?
        /// 배경을 지워 쓰는 등록 사진의 번호(1부터). 깨끗하게 오려지는 사진이 없으면 nil.
        var cut: Int?
    }
    /// 구역을 보여 주는 모양. 만들 때마다 무작위로 정하고, 문구를 고쳐 다시 만들 때는 그대로 쓴다.
    struct Look: Codable {
        var marks = "strip", point = "pill", rhythm = "alternate", align = "center", photo = "inset", list = "box", label = "text", group = "stack", part = "zigzag"
    }
    /// 구역 하나. `scenes`는 이 구역의 설명에 맞춰 새로 만들 이미지의 장면이다.
    struct Section: Codable {
        var layout: String
        var label: String
        var title: String
        var body: String
        var items: [String]
        var scenes: [String]
        /// `scenes`와 짝이 되는 등록 사진 번호(1부터). 0이면 새로 그린다.
        var photos: [Int]?
        /// `scenes`와 짝이 되는 자리. 있으면 새로 그리지 않고 등록한 사진에서 이 부분을 잘라 보여 준다.
        var spots: [Spot]?
    }
    /// 등록한 사진(1부터, 0이면 없음)의 한 부분. 왼쪽 위가 0, 오른쪽 아래가 1이다.
    struct Spot: Codable {
        var photo: Int, x: Double, y: Double, width: Double, height: Double
        var part: PhotoPart { PhotoPart(photo: photo - 1, box: CGRect(x: x, y: y, width: width, height: height)) }
    }
    var productName: String
    var headline: String
    var subheadline: String
    /// 첫 화면 바로 아래에 짧게 보여 줄 확인된 장점
    var highlights: [String]?
    var heroScene: String
    /// 이미지 모델에 보낼 영어 상품 설명
    var productEnglish: String?
    /// 사람이 상품을 지니거나 드는 방법. 가구처럼 지니지 않는 상품이면 비어 있다.
    var wear: String?
    var design: Design
    var sections: [Section]
    var faqs: [FAQ]
    var specs: [Spec]
    var checkItems: [String]

    mutating func putWordsOnTop() {
        if design.hero == "caption" { design.hero = "poster" }
        for i in sections.indices where sections[i].layout == "caption" { sections[i].layout = "poster" }
    }

    /// 판매 문구를 모두 같은 방법으로 바꾼다.
    mutating func rewrite(_ f: (_ kind: String, _ text: String) -> String) {
        headline = f("제목", headline); subheadline = f("설명", subheadline); highlights = highlights?.map { f("짧은 장점", $0) }
        for i in sections.indices {
            sections[i].label = f("작은 말", sections[i].label); sections[i].title = f("제목", sections[i].title); sections[i].body = f("본문", sections[i].body)
            sections[i].items = sections[i].items.map { f(["detail": "디테일", "around": "디테일", "reasons": "디테일", "meter": "숫자", "spotlight": "숫자", "compare": "비교", "number": "숫자", "size": "치수"][sections[i].layout] ?? "항목", $0) }
        }
        for i in faqs.indices { faqs[i].question = f("질문", faqs[i].question); faqs[i].answer = f("답", faqs[i].answer) }
        for i in specs.indices { specs[i].value = f("상품 정보", specs[i].value) }
    }

    /// 디자인을 한 줄로 줄인 것. 다음 상품이 같은 구성이 되지 않게 AI에게 알려 준다.
    var signature: String { "\(design.format.map { "양식 \($0), " } ?? "")이야기 \(design.story ?? ""), 첫 화면 \(design.hero), 글씨 \(design.type), 강조색 \(design.accent), 구성 \(sections.map(\.layout).joined(separator: ">")), \(design.look?.signature ?? "")" }

    /// 만들 이미지 목록. 열쇠는 "hero" 또는 "구역번호-장면번호".
    private func shot(_ key: String, _ scene: String, _ text: String, _ layout: String) -> Shot {
        let eaten = scene.contains(#/(?i)\b(eating|bite|mouthful)\b/#)
        let space = switch layout {
        case "poster": "Plain even background along the top edge, product large in the center and lower part."
        case "caption": "Plain even surface along the bottom edge, product large in the center and upper part."
        case "circle": "Product large and exactly centered with some background on every side, the scene fills the whole square picture."
        case "gallery": "Close detail shot."
        case "worn" where eaten: "The food is large in the front, front view."
        case "worn": "The product is large, unobstructed and faces the camera; any person is cropped below the chin or seen from behind."
        case "detail": "The whole product fills most of the frame, simple soft plain background."
        case "part": "Extreme close-up macro shot, the camera only a few centimeters away: this one part alone fills the entire frame, the rest of the product is cut off outside the frame, soft blurred background."
        case "size": "The whole product alone, straight front view, centered with even space around it, on a seamless pure white studio background with a soft shadow, no props."
        default: "Product large as the hero, fully inside the frame."
        }
        let scene = layout == "size" ? "The same product standing alone on a seamless pure white studio background, straight front view" : scene
        return Shot(key: key, scene: scene, text: text, ratio: DetailLayout.images[layout] ?? 1, space: space, small: key != "hero" && ["split", "scenes", "gallery", "detail", "part"].contains(layout), captioned: ["worn", "scenes"].contains(layout), action: eaten ? .eat : nil)
    }
    var shots: [Shot] {
        // 오려 낸 상품으로 꾸미는 첫 화면은 그릴 이미지가 없다.
        (design.hero == "stage" && design.cut != nil ? [] : [shot("hero", heroScene, "\(headline) \(subheadline)", design.hero)])
            + sections.enumerated().flatMap { i, s in
                s.scenes.enumerated().compactMap { n, scene in
                    if let photos = s.photos, photos.indices.contains(n), photos[n] > 0 { return nil }
                    if let spots = s.spots, spots.indices.contains(n), spots[n].photo > 0 { return nil }
                    var made = shot("\(i)-\(n)", scene, "\(s.title) \(s.body) \(s.items.indices.contains(n) && DetailLayout.photoLists.contains(s.layout) ? s.items[n] : "")", s.layout == "detail" && n > 0 ? "part" : s.layout)
                    if let spots = s.spots, spots.indices.contains(n), spots[n].photo < 0 { made.spot = PhotoPart(photo: -spots[n].photo - 1, box: spots[n].part.box) }
                    return made
                }
            }
    }
}

extension DetailCopy.Look {
    /// 전에 저장한 문구에 없는 모양은 기본값으로 읽는다.
    init(from decoder: Decoder) throws {
        self.init()
        let saved = try [String: String](from: decoder)
        for (name, key) in [("marks", \Self.marks), ("point", \.point), ("rhythm", \.rhythm), ("align", \.align), ("photo", \.photo), ("list", \.list), ("label", \.label), ("group", \.group), ("part", \.part)] {
            if let value = saved[name] { self[keyPath: key] = value }
        }
    }
    /// 최근 디자인 기록에 남기는 이름.
    func name(of key: WritableKeyPath<Self, String>) -> String {
        let names: [WritableKeyPath<Self, String>: String] = [\.marks: "띠", \.point: "번호", \.rhythm: "바탕", \.align: "정렬", \.photo: "사진", \.list: "목록", \.label: "이름표", \.group: "묶음", \.part: "부분"]
        return "\(names[key]!)=\(self[keyPath: key]);"
    }
    var signature: String { [\Self.marks, \.point, \.rhythm, \.align, \.photo, \.list, \.label, \.group, \.part].map(name).joined() }
    /// `DetailStyle`이 알아보는 이름.
    var classes: String { "m-\(marks) p-\(point) r-\(rhythm) a-\(align) f-\(photo) l-\(list) t-\(label) g-\(group) d-\(part)" }
}
