import AppKit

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
        case "spotlight" where !items.isEmpty:
            return section("spotlight", spotlight(items))
        case "meter" where !items.isEmpty:
            return section("meter", meter(items))
        case "reasons" where !items.isEmpty:
            return section("reasons", "<ol>\(list { n, t in "<li><i>\(n + 1)</i><div>\(pair(t).map { "<b>\(rich($0.0))</b><p>\(rich($0.1))</p>" } ?? "<b>\(rich(t))</b>")</div></li>" })</ol>")
        case "around" where items.count > 1:
            guard let cut else { return section("reasons", "<ol>\(list { n, t in "<li><i>\(n + 1)</i><div>\(pair(t).map { "<b>\(rich($0.0))</b><p>\(rich($0.1))</p>" } ?? "<b>\(rich(t))</b>")</div></li>" })</ol>") }
            let cells = items.prefix(6).enumerated().map { n, t in "<div class=\"\(n % 2 == 0 ? "l" : "r")\" style=\"grid-row:\(n / 2 + 1)\">\(pair(t).map { "<b>\(rich($0.0))</b>\(rich($0.1))" } ?? "<b>\(rich(t))</b>")</div>" }.joined()
            return section("around", "<div class=\"ring\"><img alt=\"\" src=\"\(HTMLText.clear(cut))\">\(cells)</div>")
        default:
            let extra = items.isEmpty ? "" : "<ul>\(list { _, t in "<li>\(rich(t))</li>" })</ul>"
            // 마지막 구역은 짙은 바탕으로 마무리한다.
            strong = (layout == "statement" || i == last) && !before
            return "<section class=\"statement\(strong ? "" : " plain")\" style=\"\(palette.tone(strong ? accent : calm))\">\(head)\(extra)</section>"
        }
    }

    /// 가장 센 사실 하나를 화면 폭만큼 크게 쓴다. 나머지 항목은 아래에 작게 놓는다.
    private func spotlight(_ items: [String]) -> String {
        let (name, value) = pair(items[0]) ?? ("", items[0])
        // 단위는 작게 써서 숫자가 먼저 보이게 한다.
        let size = Self.bigSize(value, width: width), long = size < 84
        let big = long ? "<p class=\"big\" style=\"font-size:84px;white-space:normal;line-height:1.2\">\(rich(value))</p>"
            : "<p class=\"big\" style=\"font-size:\(size)px\">\(value.contains(#/[0-9]/#) ? rich(value).replacing(#/[^0-9.,~]+/#) { "<i>\($0.output)</i>" } : rich(value))</p>"
        let rest = items.dropFirst().map { item in pair(item).map { "<li><span>\(rich($0.0))</span><b>\(rich($0.1))</b></li>" } ?? "<li>\(rich(item))</li>" }.joined()
        return big + (name.isEmpty ? "" : "<p class=\"what\">\(rich(name))</p>") + (rest.isEmpty ? "" : "<ul>\(rest)</ul>")
    }

    /// 한 줄에 들어가는 가장 큰 글자 크기(px). 가장 굵은 폰트로 재므로 양식이 더 가는 글씨를 써도 넘치지 않는다.
    /// 숫자가 있으면 나머지 글자는 CSS(`.spotlight .big i`)에서 0.46배로 쓴다.
    static func bigSize(_ value: String, width: Int) -> Int {
        let font = NSFont(name: "\(Settings.defaultFont)-Black", size: 100) ?? NSFont(name: "AppleSDGothicNeo-Heavy", size: 100) ?? .systemFont(ofSize: 100, weight: .black)
        let hasNumber = value.contains(#/[0-9]/#)
        let wide = value.reduce(0.0) { sum, letter in
            let own = (String(letter) as NSString).size(withAttributes: [.font: font]).width / 100
            return sum + (hasNumber && !String(letter).contains(#/[0-9.,~]/#) ? own * 0.46 : own)
        }
        return min(300, Int(Double(width - 130) / max(1, wide)))
    }

    /// 비율을 막대의 길이로 보여 준다. 가장 큰 값이 꽉 찬 막대이고, 나머지는 그에 견준 길이 그대로다.
    private func meter(_ items: [String]) -> String {
        let rows = items.compactMap { item in pair(item).flatMap { p in Self.percent(p.1).map { (name: p.0, text: p.1.replacing(#/[0-9]{4,}(?=\s*%)/#) { (Int($0.output) ?? 0).formatted(.number.locale(Locale(identifier: "ko_KR"))) }, value: $0) } } }
        let most = max(1, rows.map(\.value).max() ?? 1, rows.allSatisfy { $0.value <= 100 } ? 100 : 1)
        return "<ul>\(rows.map { "<li><p><span>\(rich($0.name))</span><b>\(rich($0.text))</b></p><div><i style=\"width:\(String(format: "%.1f", max(1.5, $0.value / most * 100)))%\"></i></div></li>" }.joined())</ul>"
    }

    /// "1,000%"의 1000. 비율이 아니면 nil.
    static func percent(_ text: String) -> Double? {
        text.firstMatch(of: #/([0-9][0-9,]*(?:\.[0-9]+)?)\s*%/#).flatMap { Double($0.output.1.replacingOccurrences(of: ",", with: "")) }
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
