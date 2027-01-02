import Foundation

/// 상세페이지를 만들 때마다 무작위로 정하는 구성. 잘 팔리는 이야기 순서 여러 가지 중 몇 가지를 뽑아 AI가 상품에 맞는 것을 고르게 하고,
/// 구역을 보여 주는 모양은 프로그램이 뽑는다. 같은 상품을 다시 만들어도 다른 페이지가 된다.
struct DetailPlan {
    /// 팔리는 이야기의 순서. `fit`은 어울리는 상품, `open`은 앞쪽 구역의 순서다.
    struct Story { let id: String, name: String, fit: String, open: String }
    static let stories = [
        Story(id: "worry", name: "고민부터", fit: "사기 전에 겪는 불편이 분명한 상품", open: "구매자가 겪는 구체적인 고민 → 그 고민이 풀리는 순간의 큰 사진 → 풀어 주는 특징들 → 상품 자체 → 쓰는 모습"),
        Story(id: "scene", name: "쓰는 순간부터", fit: "들고 입고 메거나 공간에 두는 모습이 매력인 상품", open: "실제로 쓰는 모습 여러 장 → 그 모습이 가능한 까닭 한마디 → 상품 자체 → 특징들"),
        Story(id: "close", name: "생김새부터", fit: "캐릭터, 무늬, 색, 마감처럼 보는 재미가 큰 상품", open: "아주 가까이 본 부분 → 전체 모습 → 눈에 띄는 부분마다 매력 → 쓰는 모습 → 특징들"),
        Story(id: "fact", name: "숫자와 사실부터", fit: "크기, 용량, 시간, 무게처럼 적힌 사실이 강한 상품", open: "가장 센 사실을 크게 → 그 사실이 생활에서 뜻하는 것 → 나머지 사실 → 쓰는 모습 → 상품 자체"),
        Story(id: "change", name: "달라지는 과정부터", fit: "변하거나 조리하거나 조립하거나 켜고 끄는 상품", open: "달라지는 과정이나 쓰는 순서 → 가장 좋은 순간의 큰 사진 → 특징들 → 상품 자체 → 여러 장소에서 쓰는 모습"),
        Story(id: "day", name: "하루를 따라", fit: "아침부터 밤까지 여러 때에 쓰는 상품", open: "하루의 첫 순간 → 이어지는 다른 시간과 장소마다 그때 빛나는 특징 하나씩 → 상품 자체 → 하루의 끝"),
        Story(id: "one", name: "단 하나의 이유", fit: "가장 큰 장점 하나가 뚜렷한 상품", open: "살 이유 한마디를 크게 → 그 이유를 보여 주는 사진 둘 이상 → 자세한 풀이 → 나머지 장점은 짧게 모아서 → 상품 자체"),
        Story(id: "gift", name: "떠오르는 사람", fit: "선물하거나 취향이 분명한 상품", open: "이 상품을 보면 떠오르는 사람과 상황 → 그 사람이 좋아할 부분들 → 쓰는 모습 → 상품 자체 → 특징들"),
    ]
    /// 특징을 풀어 가는 방법.
    private static let ways = [
        "point 구역을 잇달아 놓아 번호를 따라 읽게 합니다.",
        "point 구역 사이마다 다른 이미지 구역(split, overlap, slant, frame, scenes 등)을 하나씩 끼워 숨을 고르게 합니다.",
        "point는 쓰지 않습니다. 특징마다 split, overlap, frame, slant, caption, poster를 서로 다르게 골라 크게 보여 줍니다.",
        "가장 센 특징 하나만 구역 두세 개로 깊게 풀고, 나머지는 point로 간결하게 보여 줍니다.",
    ]
    private static let endings = [
        "마지막은 가장 좋은 순간의 큰 사진(poster나 caption)으로 끝냅니다.", "마지막은 이 상품이 어울리는 사람(checks)을 짚고 짧은 한마디(statement)로 끝냅니다.",
        "마지막은 첫 화면의 말에 답하는 한마디(statement)로 끝냅니다.", "마지막은 오늘 바로 해 볼 수 있는 일을 사진(overlap이나 slant)과 함께 권하며 끝냅니다.",
        "마지막은 서로 다른 때에 쓰는 모습(scenes)을 모아 보여 주며 끝냅니다.",
    ]

    /// 색을 고르는 방법.
    private static let colors = [
        "이번에는 accent를 상품에서 가장 넓은 색으로, pop을 그 맞은편 색으로 정합니다.", "이번에는 accent를 상품의 작은 부분(무늬, 단추, 끈, 고명)에서 뽑은 색으로, pop을 상품에서 가장 넓은 색으로 정합니다.",
        "이번에는 accent와 pop을 색상환에서 이웃한 두 색으로 차분하게 맞춥니다.", "이번에는 accent를 상품 색과 잘 어울리는 깊고 진한 색(남색, 짙은 초록, 자주, 먹색 가운데 하나)으로, pop을 상품의 색으로 정합니다.",
    ]

    /// 구역을 보여 주는 모양. 이름마다 고를 수 있는 것이 있고, `DetailStyle`이 그린다.
    private static let shapes: [WritableKeyPath<DetailCopy.Look, String>: [String]] = [
        \.marks: ["strip", "chips", "lines", "band", "late"], \.point: ["pill", "big", "side", "cover", "card"], \.rhythm: ["alternate", "white", "block", "soft"],
        \.align: ["center", "left"], \.photo: ["inset", "bleed", "border", "arch"], \.list: ["box", "line", "outline", "fill"], \.label: ["text", "pill", "bar", "under"], \.group: ["stack", "zigzag", "lead", "pair"],
        \.part: ["zigzag", "big", "grid", "card", "side"],
    ]

    let stories: [Story], color: String, way: String, ending: String, rest: [String], look: DetailCopy.Look
    /// AI가 고를 양식.
    let formats: [DetailFormat]

    /// `recent`에 나온 이야기와 바로 전 모양은 되도록 피한다.
    static func random(recent: [String]) -> DetailPlan {
        let last = recent.last ?? ""
        let fresh = stories.filter { s in !recent.suffix(3).contains { $0.contains("이야기 \(s.id),") } }
        var look = DetailCopy.Look()
        for (key, choices) in shapes {
            let new = choices.filter { choice in var try_ = DetailCopy.Look(); try_[keyPath: key] = choice; return !last.contains(try_.name(of: key)) }
            look[keyPath: key] = (new.isEmpty ? choices : new).randomElement()!
        }
        // 자주 되풀이되는 글 구성은 매번 몇 가지를 쉬게 한다.
        let rest = ["bubbles", "cards", "stickers", "steps", "checks", "compare"].shuffled().prefix(3)
        let ending = endings.filter { e in !rest.contains { e.contains("(\($0))") } }.randomElement()!
        return DetailPlan(stories: Array(fresh.shuffled().prefix(3)), color: colors.randomElement()!, way: ways.randomElement()!, ending: ending, rest: Array(rest), look: look, formats: DetailFormat.candidates(recent: recent))
    }

    /// AI에 보내는 말.
    var text: String {
        """
        이번 페이지의 이야기 순서입니다. 아래에서 이 상품을 가장 잘 팔 수 있는 것을 하나 골라 design.story에 그 영어 이름을 적고, 그 순서를 따릅니다.
        \(stories.map { "            - \($0.id)(\($0.name)): \($0.fit)에 어울림. \($0.open)" }.joined(separator: "\n"))
                    - 특징을 푸는 방법: \(way)
                    - \(ending)
                    - 이번에는 \(rest.joined(separator: ", ")) 구성을 쓰지 않습니다. 그 내용이 꼭 필요하면 다른 구성으로 보여 줍니다.
                    - 어느 상품에나 맞는 차례(고민 → 요약 → 착용 → 특징 3개 → 순서 → 추천)를 습관처럼 쓰지 않습니다. 구역마다 "이 상품을 살 사람이 지금 무엇이 궁금할까"를 떠올려 다음 구역을 정합니다.
        """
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
