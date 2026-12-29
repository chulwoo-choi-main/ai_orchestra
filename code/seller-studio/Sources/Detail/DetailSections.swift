import CoreGraphics
import Foundation

/// 상세페이지의 구역을 HTML로 만든다. 구역마다 모양이 다르고, 이웃한 구역의 바탕색을 번갈아 쓴다.
struct DetailSections {
    let palette: DetailPalette, width: Int, look: DetailCopy.Look
    /// 마지막 구역의 번호.
    let last: Int
    /// 짙은 바탕이 연달아 나오지 않게 한다. 색이 자주 바뀌면 어수선해 보인다.
    private var strong = true

    init(palette: DetailPalette, width: Int, look: DetailCopy.Look, last: Int) { (self.palette, self.width, self.look, self.last) = (palette, width, look, last) }

    /// 구역의 바탕과 그 위에 놓는 칸의 색.
    func ground(_ i: Int) -> (calm: RGB, card: RGB) {
        switch look.rhythm {
        case "white": (palette.page, palette.surface)
        case "soft": i % 3 == 0 ? (palette.page, palette.surface) : (palette.surface, palette.page)
        case "block": i % 4 == 2 ? (palette.tint, palette.page) : i % 4 == 0 ? (palette.surface, palette.page) : (palette.page, palette.surface)
        default: i % 2 == 0 ? (palette.page, palette.surface) : (palette.surface, palette.page)
        }
    }

    private var page: RGB { palette.page }
    private var surface: RGB { palette.surface }
    private var accent: RGB { palette.accent }
    private var pop: RGB { palette.pop }
    private func esc(_ text: String) -> String { HTMLText.esc(text) }
    private func rich(_ text: String) -> String { HTMLText.rich(text) }
    private func source(_ image: CGImage) -> String { HTMLText.source(image) }

    /// 강조한 낱말이 없는 제목은 전체를 굵게 써서 훑어볼 때 눈에 걸리게 한다.
    private func title(_ text: String, _ tag: String) -> String {
        text.trimmed.isEmpty ? "" : "<\(tag)\(text.contains("*") ? "" : " class=\"solid\"")>\(rich(text))</\(tag)>"
    }
    /// 본문의 첫 문장은 진하게 따로 놓는다. 그 줄만 읽어도 내용을 알 수 있다.
    private func words(_ body: String) -> String {
        let text = body.trimmed
        if text.isEmpty { return "" }
        if let m = text.firstMatch(of: #/^([^.!?\n]{4,56}[.!?])\s+(\S[\s\S]*)$/#) { return "<p class=\"body\"><b>\(rich(String(m.output.1)))</b>\(rich(String(m.output.2)))</p>" }
        return "<p class=\"body\">\(rich(text))</p>"
    }
    private func heading(_ label: String, _ text: String, _ body: String, hero: Bool) -> String {
        (label.trimmed.isEmpty ? "" : "<p class=\"label\">\(esc(label))</p>") + title(text, hero ? "h1" : "h2") + words(body)
    }
    /// "이름: 내용" 형식을 나눈다.
    private func pair(_ item: String) -> (String, String)? {
        let parts = item.split(separator: ":", maxSplits: 1).map { String($0).trimmed }
        return parts.count == 2 && !parts[0].isEmpty && !parts[1].isEmpty ? (parts[0], parts[1]) : nil
    }
    private func img(_ image: CGImage, _ ratio: CGFloat, exact: Bool = false, _ cls: String = "") -> String {
        let crop = ShortsRenderer.productCrop(image, preferred: ratio, closest: 1)
        let cut = image.cropping(to: crop) ?? image
        let shown = exact ? ratio : CGFloat(cut.width) / CGFloat(cut.height)
        return "<img class=\"\(cls)\" alt=\"\" style=\"aspect-ratio:\(String(format: "%.3f", shown))\" src=\"\(source(cut))\">"
    }

    /// 구역 하나. `i`는 페이지에서 몇 번째 구역인지다.
    mutating func block(_ layout: String, _ label: String, _ name: String, _ body: String, _ items: [String], _ pics: [CGImage], hero: Bool, _ i: Int) -> String {
        let head = heading(label, name, body, hero: hero)
        let (calm, card) = ground(i)
        defer { if !pics.isEmpty { strong = hero } }
        let kind = hero ? " hero" : ""
        let list = items.map(\.trimmed).filter { !$0.isEmpty }
        let ticks = list.isEmpty ? "" : "<ul class=\"ticks\">\(list.map { "<li><i>✓</i><span>\(rich($0))</span></li>" }.joined())</ul>"
        if layout == "point" {
            let photo = pics.first.map { img($0, 1) } ?? ""
let no = "<p class=\"no\">\(look.point == "big" || look.point == "side" ? "" : "POINT ")\(esc(label))</p>", text = "\(title(name, "h2"))"
            let inner = switch look.point {
            case "side": "<div class=\"two\">\(photo)<div>\(no)\(text)</div></div>\(words(body))\(ticks)"
            case "cover": "\(photo)\(no)\(text)\(words(body))\(ticks)"
            default: "\(no)\(text)\(photo)\(words(body))\(ticks)"
            }
            return "<section class=\"point\(i % 2 == 0 ? "" : " flip")\" style=\"\(palette.tone(calm));--card:\(card.hex)\"><div class=\"in\">\(inner)</div></section>"
        }
        guard let pic = pics.first else { return textBlock(layout, head, items, i) }
        let ratio = DetailPage.imageLayouts[layout] ?? 1
        switch layout {
        case "poster", "caption":
            // 글자는 사진 가장자리 색으로 이어진 바탕에 놓는다. 상품과 글자가 겹치지 않는다.
            let crop = ShortsRenderer.productCrop(pic, preferred: ratio, closest: 1)
            let cut = pic.cropping(to: crop) ?? pic
            let top = layout == "poster"
            var edge = cut.edgeColor(top: top)
            // 어중간하게 어두운 색은 탁해 보인다. 아주 어두운 사진이 아니면 밝은 색으로 옅어지게 한다.
            if edge.luminance > 0.06 { while edge.luminance < 0.78 { edge = edge.mixed(.white, 0.2) } }
            let photo = "<img alt=\"\" src=\"\(source(cut.faded(into: edge, top: top)))\">"
            let text = "<div class=\"text\">\(head)</div>"
            return "<section class=\"bleed\(kind) \(layout)\" style=\"\(palette.tone(edge))\">\(top ? text + photo : photo + text)</section>"
        case "split":
            let photo = "<div class=\"side\"><img alt=\"\" src=\"\(source(pic.cropping(to: ShortsRenderer.productCrop(pic, preferred: ratio, closest: 1)) ?? pic))\"></div>"
            let text = "<div class=\"text\">\(head)</div>"
            return "<section class=\"split\(kind)\" style=\"\(palette.tone(hero ? accent : calm))\">\(i % 2 == 0 ? text + photo : photo + text)</section>"
        case "overlap":
            return "<section class=\"overlap\(kind)\" style=\"background:\(calm.hex)\">\(img(pic, ratio))<div class=\"card\" style=\"\(palette.tone(hero ? pop : card))\">\(head)</div></section>"
        case "circle":
            return "<section class=\"circle\(kind)\" style=\"\(palette.tone(hero ? pop : calm))\">\(head)\(img(pic, 1, exact: true))</section>"
        case "slant":
            return "<section class=\"slant\(kind)\" style=\"\(palette.tone(hero ? accent : calm))\"><div class=\"text\">\(head)</div>\(img(pic, ratio))</section>"
        case "scenes":
            let figures = pics.enumerated().map { n, p in
                "<figure>\(img(p, ratio, exact: pics.count > 2 && !(pics.count % 2 == 1 && n == 0)))\(items.indices.contains(n) ? "<figcaption>\(rich(items[n]))</figcaption>" : "")</figure>"
            }.joined()
            return "<section class=\"scenes\(pics.count == 2 ? "" : pics.count % 2 == 1 ? " many odd" : " many")\" style=\"\(palette.tone(calm))\">\(head)<div class=\"set\">\(figures)</div></section>"
        case "gallery":
            let cells = pics.enumerated().map { n, p in "<figure>\(img(p, 1, exact: true))\(items.indices.contains(n) ? "<figcaption>\(rich(items[n]))</figcaption>" : "")</figure>" }.joined()
            return "<section class=\"gallery\(pics.count % 2 == 1 ? " odd" : "")\" style=\"\(palette.tone(calm))\">\(head)<div class=\"pair\">\(cells)</div></section>"
        case "worn":
            // 실제로 메고 들고 달아 둔 모습. 큰 사진을 이어 놓는다.
            let figures = pics.enumerated().map { n, p in
                "<figure>\(img(p, ratio, exact: ["lead", "pair"].contains(look.group)))\(items.indices.contains(n) && !items[n].trimmed.isEmpty ? "<figcaption>\(rich(items[n]))</figcaption>" : "")</figure>"
            }.joined()
            return "<section class=\"worn\" style=\"\(palette.tone(calm))\">\(head)\(figures)</section>"
        case "detail":
            // 상품 자체를 부분마다 사진과 설명으로 나란히 보여 준다. 항목은 "이름: 설명" 형식.
            let rows = pics.enumerated().map { n, p -> String in
                let parts = (items.indices.contains(n) ? items[n] : "").split(separator: ":", maxSplits: 1).map { String($0).trimmed }
                let words = parts.isEmpty ? "" : parts.count == 1 && parts[0].count > 14 ? "<p>\(rich(parts[0]))</p>" : "<h3>\(rich(parts[0]))</h3>\(parts.count > 1 ? "<p>\(rich(parts[1]))</p>" : "")"
                return "<div class=\"row\">\(img(p, 1, exact: true))<div><b>\(String(format: "%02d", n + 1))</b>\(words)</div></div>"
            }.joined()
            return "<section class=\"detail\" style=\"\(palette.tone(calm));--card:\(card.hex)\">\(head)\(rows)</section>"
        case "process":
            // 변화나 조리 과정을 순서대로 크게 잇는다.
            let steps = pics.enumerated().map { n, p in
                "<figure>\(img(p, ratio))<figcaption><b>\(n + 1)</b>\(items.indices.contains(n) ? "<span>\(rich(items[n]))</span>" : "")</figcaption></figure>"
            }.joined(separator: "<i class=\"next\">▼</i>")
            return "<section class=\"process\" style=\"\(palette.tone(calm))\">\(head)<div>\(steps)</div></section>"
        case "size":
            // 치수를 화살표로 그린다. 그릴 수 없으면 사진 아래에 숫자만 놓는다.
            let chart = SizeChart.html(pic, items: list, inner: width - 120, source: source, text: rich)
            let cells = (chart?.rest ?? list).map { item -> String in
                let parts = item.split(separator: ":", maxSplits: 1).map { String($0).trimmed }
                return "<li>\(parts.count == 2 ? "<span>\(rich(parts[0]))</span><b>\(rich(parts[1]))</b>" : "<b>\(rich(item))</b>")</li>"
            }.joined()
            return "<section class=\"size\" style=\"\(palette.tone(.white))\">\(head)\(chart?.chart ?? img(pic, 1))\(cells.isEmpty ? "" : "<ul>\(cells)</ul>")</section>"
        default:
            return "<section class=\"frame\(kind)\" style=\"\(palette.tone(calm))\"><div class=\"text\">\(head)</div>\(img(pic, ratio))</section>"
        }
    }

    /// 이미지 없이 글로만 보여 주는 구역.
    private mutating func textBlock(_ layout: String, _ head: String, _ raw: [String], _ i: Int) -> String {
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
            // 왼쪽은 아쉬웠던 점, 오른쪽은 달라지는 점. 항목은 "아쉬운 점 > 달라지는 점" 형식.
            let rows = items.map { $0.split(separator: ">", maxSplits: 1).map { String($0).trimmed } }.filter { $0.count == 2 && !$0.contains("") }
            return section("compare", "<div class=\"vs\"><p>이런 점이 아쉬웠다면</p><p>이렇게 달라져요</p>\(rows.map { "<div>\(rich($0[0]))</div><div>\(rich($0[1]))</div>" }.joined())</div>")
        case "number" where !items.isEmpty:
            let rows = items.map { item -> String in
                guard let (name, value) = pair(item) else { return "<li><span>\(rich(item))</span></li>" }
                // 단위는 작게 써서 숫자가 먼저 보이게 한다.
                return "<li><span>\(rich(name))</span><b>\(rich(value).replacing(#/[0-9][0-9.,~]*/#) { "<u>\($0.output)</u>" })</b></li>"
            }.joined()
            return section("number", "<ul>\(rows)</ul>")
        case "table" where !items.isEmpty:
            return section("info", "<table>\(list { _, t in pair(t).map { "<tr><th>\(rich($0.0))</th><td>\(rich($0.1))</td></tr>" } ?? "<tr><td colspan=\"2\">\(rich(t))</td></tr>" })</table>")
        default:
            let extra = items.isEmpty ? "" : "<ul>\(list { _, t in "<li>\(rich(t))</li>" })</ul>"
            // 마지막 구역은 짙은 바탕으로 마무리한다.
            strong = (layout == "statement" || i == last) && !before
            return "<section class=\"statement\(strong ? "" : " plain")\" style=\"\(palette.tone(strong ? accent : calm))\">\(head)\(extra)</section>"
        }
    }
}
