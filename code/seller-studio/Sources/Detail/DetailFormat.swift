import Foundation

/// 상세페이지의 양식. 색과 모서리만 바꾸면 모두 같은 페이지로 보이므로, 글자의 크기와 자리, 사진을 놓는 방법, 바탕을 쓰는 방법까지 양식마다 다르게 짠다.
/// 모양은 `FormatStyle`이 그린다. 전에 저장한 페이지에는 양식이 없고, 그때는 예전 모양 그대로 그린다.
struct DetailFormat {
    let id: String, name: String
    /// 어울리는 상품과, AI에게 알려 주는 짜는 방법.
    let fit: String, guide: String
    let heroes: [String]
    /// 이 양식과 맞는 모양만 남긴다. 적지 않은 것은 무엇이든 맞는다.
    let look: [WritableKeyPath<DetailCopy.Look, String>: [String]]
    /// 이 양식에서 쓰지 않는 구성.
    let avoid: [String]

    static let all = [
        DetailFormat(id: "report", name: "성분 리포트", fit: "성분표와 규격을 꼼꼼히 따져 보고 사는 상품(기능성 화장품, 건강식품, 가전, 공구)",
                     guide: "보고서처럼 왼쪽에 이름표, 오른쪽에 제목과 글이 놓입니다. 이름표(label)를 구역마다 꼭 적습니다(예: 함량, 원료, 먹는 법). meter, spotlight, table, number로 숫자를 앞세우고 문장은 짧고 담담하게 씁니다.",
                     heroes: ["stage", "frame", "split"], look: [\.align: ["left"], \.marks: ["lines", "band"], \.point: ["side", "big"], \.photo: ["inset"], \.list: ["line"], \.label: ["text"], \.part: ["side", "grid"]], avoid: ["bubbles", "stickers", "circle", "slant"]),
        DetailFormat(id: "campaign", name: "광고 캠페인", fit: "내세울 한마디가 뚜렷하고 활기찬 상품(식품, 운동, 생활용품, 전자제품)",
                     guide: "옥외 광고처럼 화면을 꽉 채운 색과 아주 큰 글자로 밀어붙입니다. 제목은 14자 이내로 짧고 세게, 본문은 두 문장까지만 씁니다. spotlight, reasons, poster가 잘 맞습니다.",
                     heroes: ["stage", "poster", "slant"], look: [\.align: ["left", "center"], \.marks: ["band", "late"], \.point: ["cover", "big"], \.photo: ["bleed"], \.list: ["fill", "outline"], \.label: ["text", "bar"]], avoid: ["table", "circle"]),
        DetailFormat(id: "magazine", name: "잡지 화보", fit: "생김새, 소재, 분위기가 매력인 상품(가구, 패션, 소품, 향)",
                     guide: "잡지 기사처럼 큰 사진이 먼저 나오고 가늘고 큰 제목과 짧은 글이 뒤따릅니다. 제목은 명사로 차분하게 끊고, 사진 구역을 많이 씁니다.",
                     heroes: ["caption", "frame", "overlap"], look: [\.align: ["left"], \.marks: ["lines", "late"], \.point: ["cover", "side"], \.photo: ["inset", "bleed"], \.list: ["line"], \.label: ["text"], \.group: ["zigzag", "lead"], \.part: ["big", "grid"]], avoid: ["bubbles", "stickers", "checks", "circle", "slant"]),
        DetailFormat(id: "night", name: "어두운 프리미엄", fit: "고급스럽거나 기술이 돋보이거나 밤에 쓰는 상품(프리미엄 식품과 건강식품, 전자제품, 조명, 침구)",
                     guide: "짙은 바탕에서 상품과 숫자만 환하게 빛납니다. 말수를 줄이고 한 구역에 사실 하나만 둡니다. spotlight, poster, number가 잘 맞습니다.",
                     heroes: ["poster", "caption", "stage"], look: [\.marks: ["band", "lines", "late"], \.point: ["cover", "big"], \.photo: ["bleed"], \.list: ["line", "outline"], \.label: ["text", "under"]], avoid: ["bubbles", "stickers", "circle"]),
        DetailFormat(id: "bento", name: "타일 모음", fit: "장점이 여러 가지라 한눈에 모아 보여 줄 상품(전자제품, 영양제, 수납, 문구)",
                     guide: "구역마다 둥근 판이고, 판 안에 사진과 짧은 사실이 타일로 놓입니다. tiles, cards, meter를 쓰고 글은 낱말로 줄입니다.",
                     heroes: ["stage", "frame", "overlap"], look: [\.marks: ["strip", "chips"], \.point: ["pill", "side"], \.rhythm: ["alternate", "block"], \.photo: ["inset"], \.list: ["box", "fill"], \.label: ["pill", "text"], \.part: ["grid", "card"]], avoid: ["slant", "compare"]),
        DetailFormat(id: "pop", name: "만화 팝", fit: "재미있고 귀엽고 젊은 상품(캐릭터, 간식, 장난감, 문구, 어린이)",
                     guide: "굵은 테두리와 단색 그림자, 통통 튀는 말투로 웃음이 나게 합니다. bubbles, stickers, around, reasons가 잘 맞습니다.",
                     heroes: ["stage", "circle", "frame"], look: [\.align: ["center"], \.marks: ["chips", "strip"], \.point: ["card", "big"], \.rhythm: ["block"], \.photo: ["inset"], \.list: ["box", "fill"], \.label: ["pill"], \.part: ["card", "grid"]], avoid: ["table", "slant", "split"]),
        DetailFormat(id: "quiet", name: "공식몰 미니멀", fit: "단정하고 믿음이 중요한 상품(기초 화장품, 건강식품, 생활 가전, 주방)",
                     guide: "브랜드 공식 홈페이지처럼 여백이 넓고 글자가 작습니다. 제목은 짧은 단정, 본문은 한두 문장. 꾸미는 말과 느낌표를 쓰지 않습니다.",
                     heroes: ["stage", "frame", "caption"], look: [\.align: ["center"], \.marks: ["band", "late"], \.point: ["big", "cover"], \.rhythm: ["white", "soft"], \.photo: ["inset"], \.list: ["line"], \.label: ["text"], \.group: ["stack", "pair"], \.part: ["big", "grid"]], avoid: ["bubbles", "stickers", "slant", "circle", "compare"]),
        DetailFormat(id: "diary", name: "사진 일기", fit: "일상과 추억, 선물, 취향이 떠오르는 상품(인형, 소품, 디저트, 캠핑)",
                     guide: "사진첩처럼 인화한 사진이 먼저 붙고 그 아래에 말하듯 쓴 글이 이어집니다. 이름표(label)에는 때와 장소를 적습니다(예: 토요일 오후, 창가에서). worn, scenes, gallery를 많이 씁니다.",
                     heroes: ["frame", "overlap", "circle"], look: [\.align: ["left", "center"], \.marks: ["late", "chips"], \.point: ["pill", "side"], \.rhythm: ["soft"], \.photo: ["border"], \.list: ["line"], \.label: ["under", "text"], \.group: ["zigzag", "pair"], \.part: ["zigzag", "grid"]], avoid: ["table", "slant", "split", "compare"]),
    ]

    static func named(_ id: String?) -> DetailFormat? { all.first { $0.id == id } }

    /// 최근 세 번에 쓴 양식은 빼고 고를 것을 무작위로 뽑는다. AI가 이 가운데 상품에 맞는 것을 고른다.
    static func candidates(recent: [String]) -> [DetailFormat] {
        Array(all.filter { f in !recent.suffix(3).contains { $0.contains("양식 \(f.id),") } }.shuffled().prefix(3))
    }

    /// 이번에 쓸 첫 화면. AI에게 맡기면 늘 같은 것을 고르므로 프로그램이 뽑는다. 바로 전에 쓴 것은 피한다.
    func hero(recent: [String], hasCut: Bool) -> String {
        let able = heroes.filter { hasCut || $0 != "stage" }, fresh = able.filter { recent.last?.contains("첫 화면 \($0),") != true }
        // 오려 낸 상품을 크게 세운 화면이 가장 눈에 띄므로 조금 더 자주 쓴다.
        return (hasCut && fresh.contains("stage") && Bool.random() ? "stage" : fresh.randomElement()) ?? able[0]
    }

    /// 무작위로 뽑은 모양을 이 양식에 맞게 고친다.
    func fitted(_ given: DetailCopy.Look) -> DetailCopy.Look {
        var given = given
        for (key, choices) in look where !choices.contains(given[keyPath: key]) { given[keyPath: key] = choices.randomElement()! }
        return given
    }
}
