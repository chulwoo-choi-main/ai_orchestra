import Foundation

/// 이 상품 자체를 조사한 결과. 포장의 글자, 공식 홈페이지, 판매 페이지에서 찾은 사실과 그 페이지들의 구성이다.
struct ProductStudy: Codable, Sendable {
    /// `source`는 웹 주소이거나, 포장에서 읽었으면 `label`이다.
    struct Fact: Codable, Sendable, Equatable { var kind: String, text: String, source: String }
    /// 공식 홈페이지나 판매 페이지가 상품을 보여 주는 방법.
    struct Look: Codable, Sendable { var url: String, mood: String, flow: String, hook: String }
    static let label = "포장"

    /// 찾은 정확한 상품명. 못 찾았으면 비어 있다.
    var product = ""
    /// 페이지를 직접 열어 대조했거나 포장에서 읽은 사실. 페이지의 문구에 쓴다.
    var facts: [Fact] = []
    /// 검색에는 나왔지만 원문을 확인하지 못한 사실. 문구에는 쓰지 않고 판매자에게만 알린다.
    var unsure: [Fact] = []
    /// 사진의 포장끼리 숫자가 다른 것. "글루타치온: 100mg / 250mg"
    var differ: [String] = []
    /// 가장 강한 살 이유부터.
    var strengths: [String] = []
    var looks: [Look] = []

    static func line(_ fact: Fact) -> String { ["기능성", "기타"].contains(fact.kind) || fact.text.contains(fact.kind) ? fact.text : "\(fact.kind): \(fact.text)" }
    var lines: [String] { facts.map(Self.line) }

    /// 문구와 디자인을 정하는 AI에게 넘기는 말. 사실은 상품 정보로 따로 넘긴다.
    var summary: String {
        let order = strengths.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
        let pages = looks.map { "- 분위기: \($0.mood) / 보여 주는 순서: \($0.flow) / 눈을 끄는 방법: \($0.hook)" }.joined(separator: "\n")
        return (order.isEmpty ? "" : "\n[이 상품의 강점] 센 것부터입니다.\n\(order)\n") + (pages.isEmpty ? "" : "\n[이 상품의 공식·판매 페이지] 분위기와 구성만 참고하고 문장은 옮기지 않습니다.\n\(pages)\n")
    }

    var notes: [String] {
        var notes: [String] = differ.isEmpty ? [] : ["사진마다 포장의 숫자가 달라요: \(differ.joined(separator: ", ")). 문구에는 쓰지 않았어요. 지금 파는 상품의 숫자를 특징에 적고, 예전 포장 사진은 빼 주세요."]
        let web = facts.filter { $0.source != Self.label }.count
        if web > 0 { notes.append("웹에서 찾은 사실 \(web)개를 문구에 썼어요. \"상품 자료.txt\"의 출처에서 지금 파는 상품과 같은지 확인해 주세요.") }
        if !unsure.isEmpty { notes.append("원문을 확인하지 못해 쓰지 않은 내용이 \(unsure.count)개 있어요. 맞으면 특징에 적어 주세요: \(unsure.prefix(3).map(\.text).joined(separator: " / "))") }
        return notes
    }

    var fileText: String {
        func list(_ facts: [Fact]) -> String { facts.isEmpty ? "- 없음" : facts.map { "- \(Self.line($0))\n  출처: \($0.source)" }.joined(separator: "\n") }
        return """
        상품 자료
        AI가 포장과 웹에서 찾은 내용이에요. 상품이 새로 바뀌면 내용도 달라질 수 있으니 출처를 직접 확인해 주세요.

        [찾은 상품] \(product.isEmpty ? "확인 안 됨" : product)

        [강조한 점]
        \(strengths.isEmpty ? "- 없음" : strengths.map { "- \($0)" }.joined(separator: "\n"))

        [확인한 사실]
        \(list(facts))

        [확인 안 됨: 문구에 쓰지 않았어요]
        \(list(unsure))

        [사진마다 다른 숫자: 문구에 쓰지 않았어요]
        \(differ.isEmpty ? "- 없음" : differ.map { "- \($0)" }.joined(separator: "\n"))

        [참고한 페이지의 구성]
        \(looks.isEmpty ? "- 없음" : looks.map { "- \($0.url)\n  분위기: \($0.mood)\n  순서: \($0.flow)\n  눈을 끄는 방법: \($0.hook)" }.joined(separator: "\n"))
        """
    }
}
