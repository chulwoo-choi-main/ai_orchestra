import CoreGraphics
import Foundation

/// 상세페이지의 구역을 HTML로 만든다. 구역마다 모양이 다르고, 이웃한 구역의 바탕색을 번갈아 쓴다.
struct DetailSections {
    let palette: DetailPalette, width: Int, look: DetailCopy.Look
    /// 마지막 구역의 번호.
    let last: Int
    /// 양식의 이름과, 배경을 지운 상품.
    let format: String?, cut: CGImage?
    /// 짙은 바탕이 연달아 나오지 않게 한다. 색이 자주 바뀌면 어수선해 보인다.
    var strong = true

    init(palette: DetailPalette, width: Int, look: DetailCopy.Look, last: Int, format: String?, cut: CGImage?) { (self.palette, self.width, self.look, self.last, self.format, self.cut) = (palette, width, look, last, format, cut) }

    /// 구역의 바탕과 그 위에 놓는 칸의 색.
    func ground(_ i: Int) -> (calm: RGB, card: RGB) {
        if let own = FormatStyle.ground(format, i, palette) { return own }
        return switch look.rhythm {
        case "white": (palette.page, palette.surface)
        case "soft": i % 3 == 0 ? (palette.page, palette.surface) : (palette.surface, palette.page)
        case "block": i % 4 == 2 ? (palette.tint, palette.page) : i % 4 == 0 ? (palette.surface, palette.page) : (palette.page, palette.surface)
        default: i % 2 == 0 ? (palette.page, palette.surface) : (palette.surface, palette.page)
        }
    }

    /// 구역 하나. `i`는 페이지에서 몇 번째 구역인지다.
    mutating func block(_ layout: String, _ label: String, _ name: String, _ body: String, _ items: [String], _ pics: [CGImage], hero: Bool, _ i: Int) -> String {
        defer { if !pics.isEmpty { strong = hero } }
        if layout == "point" { return point(label, name, body, items, pics.first, i) }
        let head = heading(label, name, body, hero: hero)
        if layout == "stage", let cut { return stage(cut, head, kind: hero ? " hero" : "") }
        guard let pic = pics.first else { return textBlock(layout, head, items, i) }
        let calm = ground(i).calm, ratio = DetailPage.imageLayouts[layout] ?? 1
        // 첫 화면에서는 같은 구성도 더 짙은 바탕을 쓴다.
        let kind = hero ? " hero" : format != nil && i % 2 == 0 ? " flip" : "", soft = palette.tone(hero ? pop : calm), deep = palette.tone(hero ? accent : calm)
        switch layout {
        case "poster", "caption": return bleed(pic, ratio, head, kind + " " + layout, textFirst: layout == "poster")
        case "split":
            let photo = "<div class=\"side\"><img alt=\"\" src=\"\(source(pic.productCropped(ratio)))\"></div>", text = "<div class=\"text\">\(head)</div>"
            return "<section class=\"split\(kind)\" style=\"\(deep)\">\(i % 2 == 0 ? text + photo : photo + text)</section>"
        case "overlap":
            return "<section class=\"overlap\(kind)\" style=\"background:\(calm.hex)\">\(img(pic, ratio))<div class=\"card\" style=\"\(palette.tone(hero ? pop : ground(i).card))\">\(head)</div></section>"
        case "circle": return "<section class=\"circle\(kind)\" style=\"\(soft)\">\(head)\(img(pic, 1, exact: true))</section>"
        case "slant": return "<section class=\"slant\(kind)\" style=\"\(deep)\"><div class=\"text\">\(head)</div>\(img(pic, ratio))</section>"
        case "scenes": return scenes(pics, ratio, items, head, i)
        case "gallery": return gallery(pics, items, head, i)
        case "worn": return worn(pics, ratio, items, head, i)
        case "detail": return detail(pics, items, head, i)
        case "process": return process(pics, ratio, items, head, i)
        case "size": return size(pic, items, head)
        case "tiles": return tiles(pic, ratio, items, head, i)
        default: return "<section class=\"frame\(kind)\" style=\"\(palette.tone(calm))\"><div class=\"text\">\(head)</div>\(img(pic, ratio))</section>"
        }
    }

    // MARK: 사진이 들어가는 구역

    /// 번호를 붙인 특징 하나.
    private func point(_ label: String, _ name: String, _ body: String, _ items: [String], _ pic: CGImage?, _ i: Int) -> String {
        let (calm, card) = ground(i), list = items.map(\.trimmed).filter { !$0.isEmpty }
        let ticks = list.isEmpty ? "" : "<ul class=\"ticks\">\(list.map { "<li><i>✓</i><span>\(rich($0))</span></li>" }.joined())</ul>"
        let photo = pic.map { img($0, 1) } ?? ""
        let no = "<p class=\"no\">\(look.point == "big" || look.point == "side" ? "" : "POINT ")\(esc(label))</p>", text = title(name, "h2")
        let inner = switch look.point {
        case "side": "<div class=\"two\">\(photo)<div>\(no)\(text)</div></div>\(words(body))\(ticks)"
        case "cover": "\(photo)\(no)\(text)\(words(body))\(ticks)"
        default: "\(no)\(text)\(photo)\(words(body))\(ticks)"
        }
        return "<section class=\"point\(i % 2 == 0 ? "" : " flip")\" style=\"\(palette.tone(calm));--card:\(card.hex)\"><div class=\"in\">\(inner)</div></section>"
    }

    /// 글자를 사진 가장자리 색으로 이어진 바탕에 놓는다. 상품과 글자가 겹치지 않는다.
    private func bleed(_ pic: CGImage, _ ratio: CGFloat, _ head: String, _ name: String, textFirst top: Bool) -> String {
        let cut = pic.productCropped(ratio)
        var edge = cut.edgeColor(top: top)
        // 어중간하게 어두운 색은 탁해 보인다. 아주 어두운 사진이 아니면 밝은 색으로 옅어지게 한다.
        if palette.isDark { edge = palette.page } else if edge.luminance > 0.06 { while edge.luminance < 0.78 { edge = edge.mixed(.white, 0.2) } }
        let photo = "<img alt=\"\" src=\"\(source(cut.faded(into: edge, top: top)))\">", text = "<div class=\"text\">\(head)</div>"
        return "<section class=\"bleed\(name)\" style=\"\(palette.tone(edge))\">\(top ? text + photo : photo + text)</section>"
    }

    /// 배경을 지운 상품을 색 바탕에 크게 세운다.
    private func stage(_ cut: CGImage, _ head: String, kind: String) -> String {
        let bg = switch format {
        case "night": palette.page
        case "quiet", "report": palette.surface
        case "campaign": palette.accent
        default: palette.pop
        }
        let ink = RGB(r: 0, g: 0, b: 0), floor = palette.isDark ? palette.surface : bg.mixed(bg.luminance > 0.7 ? palette.accent : ink, 0.1)
        return "<section class=\"stage\(kind)\" style=\"\(palette.tone(bg));--floor:\(floor.hex);--shade:\(palette.isDark ? palette.accent.mixed(palette.page, 0.72).hex : floor.mixed(ink, 0.16).hex)\">\(head)<div class=\"show\"><img alt=\"\" src=\"\(HTMLText.clear(cut))\"></div></section>"
    }

    /// 사진 한 장과 짧은 사실을 타일로 모은다. 항목은 "이름: 사실" 형식.
    private func tiles(_ pic: CGImage, _ ratio: CGFloat, _ items: [String], _ head: String, _ i: Int) -> String {
        let (calm, card) = ground(i)
        let cells = items.map { item in pair(item).map { "<div><span>\(rich($0.0))</span><b>\(rich($0.1))</b></div>" } ?? "<div><b>\(rich(item))</b></div>" }.joined()
        return "<section class=\"tiles\" style=\"\(palette.tone(calm));--card:\(card.hex)\">\(head)<div class=\"mix\">\(img(pic, ratio))\(cells)</div></section>"
    }

    private func scenes(_ pics: [CGImage], _ ratio: CGFloat, _ items: [String], _ head: String, _ i: Int) -> String {
        let odd = pics.count % 2 == 1, figures = pics.enumerated().map { n, p in figure(img(p, ratio, exact: pics.count > 2 && !(odd && n == 0)), items, n) }.joined()
        return "<section class=\"scenes\(pics.count == 2 ? "" : odd ? " many odd" : " many")\" style=\"\(palette.tone(ground(i).calm))\">\(head)<div class=\"set\">\(figures)</div></section>"
    }

    private func gallery(_ pics: [CGImage], _ items: [String], _ head: String, _ i: Int) -> String {
        let cells = pics.enumerated().map { n, p in figure(img(p, 1, exact: true), items, n) }.joined()
        return "<section class=\"gallery\(pics.count % 2 == 1 ? " odd" : "")\" style=\"\(palette.tone(ground(i).calm))\">\(head)<div class=\"pair\">\(cells)</div></section>"
    }

    /// 실제로 메고 들고 달아 둔 모습. 큰 사진을 이어 놓는다.
    private func worn(_ pics: [CGImage], _ ratio: CGFloat, _ items: [String], _ head: String, _ i: Int) -> String {
        let figures = pics.enumerated().map { n, p in
            figure(img(p, ratio, exact: ["lead", "pair"].contains(look.group)), items.indices.contains(n) && items[n].trimmed.isEmpty ? [] : items, n)
        }.joined()
        return "<section class=\"worn\" style=\"\(palette.tone(ground(i).calm))\">\(head)\(figures)</section>"
    }

    /// 상품 자체를 부분마다 사진과 설명으로 나란히 보여 준다. 항목은 "이름: 설명" 형식.
    private func detail(_ pics: [CGImage], _ items: [String], _ head: String, _ i: Int) -> String {
        let (calm, card) = ground(i)
        let rows = pics.enumerated().map { n, p -> String in
            let parts = items.indices.contains(n) ? split(items[n]) : []
            let words = parts.isEmpty ? "" : parts.count == 1 && parts[0].count > 14 ? "<p>\(rich(parts[0]))</p>" : "<h3>\(rich(parts[0]))</h3>\(parts.count > 1 ? "<p>\(rich(parts[1]))</p>" : "")"
            return "<div class=\"row\">\(img(p, 1, exact: true))<div><b>\(String(format: "%02d", n + 1))</b>\(words)</div></div>"
        }.joined()
        return "<section class=\"detail\" style=\"\(palette.tone(calm));--card:\(card.hex)\">\(head)\(rows)</section>"
    }

    /// 변화나 조리 과정을 순서대로 크게 잇는다.
    private func process(_ pics: [CGImage], _ ratio: CGFloat, _ items: [String], _ head: String, _ i: Int) -> String {
        let steps = pics.enumerated().map { n, p in
            "<figure>\(img(p, ratio))<figcaption><b>\(n + 1)</b>\(items.indices.contains(n) ? "<span>\(rich(items[n]))</span>" : "")</figcaption></figure>"
        }.joined(separator: "<i class=\"next\">▼</i>")
        return "<section class=\"process\" style=\"\(palette.tone(ground(i).calm))\">\(head)<div>\(steps)</div></section>"
    }

    /// 치수를 화살표로 그린다. 그릴 수 없으면 사진 아래에 숫자만 놓는다.
    private func size(_ pic: CGImage, _ items: [String], _ head: String) -> String {
        let list = items.map(\.trimmed).filter { !$0.isEmpty }, chart = SizeChart.html(pic, items: list, inner: width - 120, source: source, text: rich)
        let cells = (chart?.rest ?? list).map { item -> String in
            let parts = split(item)
            return "<li>\(parts.count == 2 ? "<span>\(rich(parts[0]))</span><b>\(rich(parts[1]))</b>" : "<b>\(rich(item))</b>")</li>"
        }.joined()
        return "<section class=\"size\" style=\"\(palette.tone(.white))\">\(head)\(chart?.chart ?? img(pic, 1))\(cells.isEmpty ? "" : "<ul>\(cells)</ul>")</section>"
    }
}
