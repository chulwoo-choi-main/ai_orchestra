import Foundation

extension DetailSections {
    /// 이미지 없이 글로만 보여 주는 구역.
    mutating func textBlock(_ layout: String, _ head: String, _ raw: [String], _ i: Int) -> String {
        let items = raw.map(\.trimmed).filter { !$0.isEmpty }
        let (calm, card) = ground(i)
        func list(_ body: (Int, String) -> String) -> String { items.enumerated().map { body($0.offset, $0.element) }.joined() }
        if items.isEmpty && head.isEmpty { return "" }
        let before = strong
        strong = false
        func section(_ name: String, _ inner: String) -> String { "<section class=\"\(name)\" style=\"\(palette.tone(calm));--card:\(card.hex)\">\(head)\(inner)</section>" }
        switch layout {
        case "cards" where !items.isEmpty:
            return section("cards\(items.count % 2 == 1 ? " odd" : "")", "<div class=\"grid\">\(list { n, t in "<div><i>\(String(format: "%02d", n + 1))</i>\(pair(t).map { "<small>\(rich($0.0))</small>\(rich($0.1))" } ?? rich(t))</div>" })</div>")
        case "steps" where !items.isEmpty:
            return section("steps", "<ol>\(list { n, t in "<li><b>\(n + 1)</b><span>\(rich(t))</span></li>" })</ol>")
        case "bubbles" where !items.isEmpty:
            return section("bubbles", "<div class=\"talk\">" + list { n, t in "<p class=\"say\" style=\"\(palette.tone(n % 2 == 0 ? card : accent))\">\(rich(t))</p>" } + "</div>")
        case "stickers" where !items.isEmpty, "ticker" where !items.isEmpty:
            return section("stickers", "<div>\(list { _, t in "<span>\(rich(t))</span>" })</div>")
        case "checks" where !items.isEmpty:
            return section("checks", "<ul>\(list { _, t in "<li><i>✓</i><span>\(rich(t))</span></li>" })</ul>")
        case "compare" where items.contains { $0.contains(">") }:
            return section("compare", compareRows(items))
        case "number" where !items.isEmpty:
            return section("number", numberRows(items))
        case "table" where !items.isEmpty:
            return section("info", "<table>\(list { _, t in pair(t).map { "<tr><th>\(rich($0.0))</th><td>\(rich($0.1))</td></tr>" } ?? "<tr><td colspan=\"2\">\(rich(t))</td></tr>" })</table>")
        default:
            let extra = items.isEmpty ? "" : "<ul>\(list { _, t in "<li>\(rich(t))</li>" })</ul>"
            // 마지막 구역은 짙은 바탕으로 마무리한다.
            strong = (layout == "statement" || i == last) && !before
            return "<section class=\"statement\(strong ? "" : " plain")\" style=\"\(palette.tone(strong ? accent : calm))\">\(head)\(extra)</section>"
        }
    }

    private func compareRows(_ items: [String]) -> String {
        // 왼쪽은 아쉬웠던 점, 오른쪽은 달라지는 점. 항목은 "아쉬운 점 > 달라지는 점" 형식.
        let rows = items.map { $0.split(separator: ">", maxSplits: 1).map { String($0).trimmed } }.filter { $0.count == 2 && !$0.contains("") }
        return "<div class=\"vs\"><p>이런 점이 아쉬웠다면</p><p>이 상품은 이래요</p>\(rows.map { "<div>\(rich($0[0]))</div><div>\(rich($0[1]))</div>" }.joined())</div>"
    }

    private func numberRows(_ items: [String]) -> String {
        let rows = items.map { item -> String in
            guard let (name, value) = pair(item) else { return "<li><span>\(rich(item))</span></li>" }
            // 단위는 작게 써서 숫자가 먼저 보이게 한다.
            return "<li><span>\(rich(name))</span><b>\(rich(value).replacing(#/[0-9][0-9.,~]*/#) { "<u>\($0.output)</u>" })</b></li>"
        }.joined()
        return "<ul>\(rows)</ul>"
    }
}
