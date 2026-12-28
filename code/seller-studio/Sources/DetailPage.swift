import AppKit

/// 상품마다 다른 상세페이지의 HTML을 만든다. 색, 글씨 느낌, 구역의 종류와 순서는 `DetailCopy`가 정한다.
enum DetailPage {
    /// 이미지가 들어가는 구성과, 만들 이미지의 가로÷세로 비율.
    static let imageLayouts: [String: CGFloat] = ["poster": 0.8, "caption": 0.8, "split": 0.62, "overlap": 1, "frame": 1.25, "circle": 1, "slant": 0.95, "scenes": 0.85, "point": 1, "gallery": 1, "worn": 0.85, "detail": 1, "size": 1]
    /// 사진마다 설명이 하나씩 붙는 구성.
    static let photoLists = ["scenes", "gallery", "worn", "detail"]
    static let heroLayouts = ["poster", "caption", "split", "overlap", "circle", "slant", "frame"]
    static let itemLayouts = ["cards", "steps", "bubbles", "stickers", "checks", "compare", "number", "table"]
    static let layouts = ["poster", "caption", "split", "overlap", "frame", "circle", "slant", "scenes", "point", "gallery", "worn", "detail", "size", "statement"] + itemLayouts

    static func html(copy: DetailCopy, info: ProductInfo, images: [String: Asset], width: Int) -> String {
        let d = copy.design
        let page = RGB(hex: d.background) ?? .white
        var accent = RGB(hex: d.accent) ?? RGB.ink, pop = RGB(hex: d.pop) ?? accent.mixed(.white, 0.7)
        // 아이보리나 하늘색처럼 옅은 강조색은 흰 바탕에 묻힌다. 더 진한 색과 자리를 바꾸거나 진하게 만든다.
        if accent.contrast(page) < 2.4, pop.contrast(page) > accent.contrast(page) { swap(&accent, &pop) }
        for _ in 0..<8 where accent.contrast(page) < 2.4 { accent = accent.mixed(RGB(r: 0, g: 0, b: 0), 0.12) }
        let surface = RGB(hex: d.surface) ?? accent.mixed(.white, 0.9)
        let deep = accent.mixed(RGB(r: 0, g: 0, b: 0), 0.68)
        /// 짙은 바탕이 연달아 나오지 않게 한다. 색이 자주 바뀌면 어수선해 보인다.
        var strong = true

        /// 바탕색에 맞춰 글자색과 강조색을 읽히는 색으로 정한다.
        func tone(_ bg: RGB) -> String {
            let text = bg.textColor
            let same = bg.contrast(accent) < 1.6
            // 어두운 바탕에서는 둘 중 더 환한 색으로 강조한다. 어두운 색을 억지로 밝히면 회색처럼 흐려진다.
            let bright = accent.luminance > pop.luminance ? accent : pop
            let mark = (bg.luminance < 0.12 ? bright : same ? pop : accent).readable(on: bg)
            return "background:\(bg.hex);color:\(text.hex);--hl:\(mark.hex);--hlt:\(mark.textColor.hex);--mute:\(text.mixed(bg, 0.22).hex);--mk:\(mark.mixed(bg, 0.72).hex);--line:\(text.mixed(bg, 0.82).hex);--text:\(text.hex)"
        }
        /// 강조한 낱말이 없는 제목은 전체를 굵게 써서 훑어볼 때 눈에 걸리게 한다.
        func title(_ text: String, _ tag: String) -> String {
            text.trimmed.isEmpty ? "" : "<\(tag)\(text.contains("*") ? "" : " class=\"solid\"")>\(rich(text))</\(tag)>"
        }
        /// 본문의 첫 문장은 진하게 따로 놓는다. 그 줄만 읽어도 내용을 알 수 있다.
        func words(_ body: String) -> String {
            let text = body.trimmed
            if text.isEmpty { return "" }
            if let m = text.firstMatch(of: #/^([^.!?\n]{4,56}[.!?])\s+(\S[\s\S]*)$/#) { return "<p class=\"body\"><b>\(rich(String(m.output.1)))</b>\(rich(String(m.output.2)))</p>" }
            return "<p class=\"body\">\(rich(text))</p>"
        }
        func heading(_ label: String, _ text: String, _ body: String, hero: Bool) -> String {
            (label.trimmed.isEmpty ? "" : "<p class=\"label\">\(esc(label))</p>") + title(text, hero ? "h1" : "h2") + words(body)
        }
        /// "이름: 내용" 형식을 나눈다.
        func pair(_ item: String) -> (String, String)? {
            let parts = item.split(separator: ":", maxSplits: 1).map { String($0).trimmed }
            return parts.count == 2 && !parts[0].isEmpty && !parts[1].isEmpty ? (parts[0], parts[1]) : nil
        }
        func img(_ image: CGImage, _ ratio: CGFloat, exact: Bool = false, _ cls: String = "") -> String {
            let crop = ShortsRenderer.productCrop(image, preferred: ratio, closest: 1)
            let cut = image.cropping(to: crop) ?? image
            let shown = exact ? ratio : CGFloat(cut.width) / CGFloat(cut.height)
            return "<img class=\"\(cls)\" alt=\"\" style=\"aspect-ratio:\(String(format: "%.3f", shown))\" src=\"\(source(cut))\">"
        }

        func block(_ layout: String, _ label: String, _ name: String, _ body: String, _ items: [String], _ pics: [CGImage], hero: Bool, _ i: Int) -> String {
            let head = heading(label, name, body, hero: hero)
            let calm = i % 2 == 0 ? page : surface
            defer { if !pics.isEmpty { strong = hero } }
            let kind = hero ? " hero" : ""
            let list = items.map(\.trimmed).filter { !$0.isEmpty }
            let ticks = list.isEmpty ? "" : "<ul class=\"ticks\">\(list.map { "<li><i>✓</i><span>\(rich($0))</span></li>" }.joined())</ul>"
            if layout == "point" {
                let photo = pics.first.map { img($0, 1) } ?? ""
                return "<section class=\"point\" style=\"\(tone(calm));--card:\((i % 2 == 0 ? surface : page).hex)\"><p class=\"no\">POINT \(esc(label))</p>\(title(name, "h2"))\(photo)\(words(body))\(ticks)</section>"
            }
            guard let pic = pics.first else { return textBlock(layout, head, items, i) }
            let ratio = imageLayouts[layout] ?? 1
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
                return "<section class=\"bleed\(kind) \(layout)\" style=\"\(tone(edge))\">\(top ? text + photo : photo + text)</section>"
            case "split":
                let photo = "<div class=\"side\"><img alt=\"\" src=\"\(source(pic.cropping(to: ShortsRenderer.productCrop(pic, preferred: ratio, closest: 1)) ?? pic))\"></div>"
                let text = "<div class=\"text\">\(head)</div>"
                return "<section class=\"split\(kind)\" style=\"\(tone(hero ? accent : calm))\">\(i % 2 == 0 ? text + photo : photo + text)</section>"
            case "overlap":
                return "<section class=\"overlap\(kind)\" style=\"background:\(calm.hex)\">\(img(pic, ratio))<div class=\"card\" style=\"\(tone(hero ? pop : (i % 2 == 0 ? surface : page)))\">\(head)</div></section>"
            case "circle":
                return "<section class=\"circle\(kind)\" style=\"\(tone(hero ? pop : calm))\">\(head)\(img(pic, 1, exact: true))</section>"
            case "slant":
                return "<section class=\"slant\(kind)\" style=\"\(tone(hero ? accent : calm))\"><div class=\"text\">\(head)</div>\(img(pic, ratio))</section>"
            case "scenes":
                let figures = pics.enumerated().map { n, p in
                    "<figure>\(img(p, ratio, exact: pics.count > 2 && !(pics.count % 2 == 1 && n == 0)))\(items.indices.contains(n) ? "<figcaption>\(rich(items[n]))</figcaption>" : "")</figure>"
                }.joined()
                return "<section class=\"scenes\(pics.count == 2 ? "" : pics.count % 2 == 1 ? " many odd" : " many")\" style=\"\(tone(calm))\">\(head)<div class=\"set\">\(figures)</div></section>"
            case "gallery":
                let cells = pics.enumerated().map { n, p in "<figure>\(img(p, 1, exact: true))\(items.indices.contains(n) ? "<figcaption>\(rich(items[n]))</figcaption>" : "")</figure>" }.joined()
                return "<section class=\"gallery\(pics.count % 2 == 1 ? " odd" : "")\" style=\"\(tone(calm))\">\(head)<div class=\"pair\">\(cells)</div></section>"
            case "worn":
                // 실제로 메고 들고 달아 둔 모습. 큰 사진을 이어 놓는다.
                let figures = pics.enumerated().map { n, p in
                    "<figure>\(img(p, ratio))\(items.indices.contains(n) && !items[n].trimmed.isEmpty ? "<figcaption>\(rich(items[n]))</figcaption>" : "")</figure>"
                }.joined()
                return "<section class=\"worn\" style=\"\(tone(calm))\">\(head)\(figures)</section>"
            case "detail":
                // 상품 자체를 부분마다 사진과 설명으로 나란히 보여 준다. 항목은 "이름: 설명" 형식.
                let rows = pics.enumerated().map { n, p -> String in
                    let parts = (items.indices.contains(n) ? items[n] : "").split(separator: ":", maxSplits: 1).map { String($0).trimmed }
                    let words = parts.isEmpty ? "" : parts.count == 1 && parts[0].count > 14 ? "<p>\(rich(parts[0]))</p>" : "<h3>\(rich(parts[0]))</h3>\(parts.count > 1 ? "<p>\(rich(parts[1]))</p>" : "")"
                    return "<div class=\"row\">\(img(p, 1, exact: true))<div><b>\(String(format: "%02d", n + 1))</b>\(words)</div></div>"
                }.joined()
                return "<section class=\"detail\" style=\"\(tone(calm))\">\(head)\(rows)</section>"
            case "size":
                // 치수를 화살표로 그린다. 그릴 수 없으면 사진 아래에 숫자만 놓는다.
                let chart = SizeChart.html(pic, items: list, inner: width - 120, source: source, text: rich)
                let cells = (chart?.rest ?? list).map { item -> String in
                    let parts = item.split(separator: ":", maxSplits: 1).map { String($0).trimmed }
                    return "<li>\(parts.count == 2 ? "<span>\(rich(parts[0]))</span><b>\(rich(parts[1]))</b>" : "<b>\(rich(item))</b>")</li>"
                }.joined()
                return "<section class=\"size\" style=\"\(tone(.white))\">\(head)\(chart?.chart ?? img(pic, 1))\(cells.isEmpty ? "" : "<ul>\(cells)</ul>")</section>"
            default:
                return "<section class=\"frame\(kind)\" style=\"\(tone(calm))\"><div class=\"text\">\(head)</div>\(img(pic, ratio))</section>"
            }
        }

        func textBlock(_ layout: String, _ head: String, _ raw: [String], _ i: Int) -> String {
            let items = raw.map(\.trimmed).filter { !$0.isEmpty }
            let calm = i % 2 == 0 ? page : surface, card = i % 2 == 0 ? surface : page
            func list(_ body: (Int, String) -> String) -> String { items.enumerated().map { body($0.offset, $0.element) }.joined() }
            if items.isEmpty && head.isEmpty { return "" }
            let before = strong
            strong = false
            func section(_ name: String, _ inner: String) -> String { "<section class=\"\(name)\" style=\"\(tone(calm));--card:\(card.hex)\">\(head)\(inner)</section>" }
            switch layout {
            case "cards" where !items.isEmpty:
                return section("cards\(items.count % 2 == 1 ? " odd" : "")", "<div class=\"grid\">\(list { n, t in "<div><i>\(String(format: "%02d", n + 1))</i>\(pair(t).map { "<small>\(rich($0.0))</small>\(rich($0.1))" } ?? rich(t))</div>" })</div>")
            case "steps" where !items.isEmpty:
                return section("steps", "<ol>\(list { n, t in "<li><b>\(n + 1)</b><span>\(rich(t))</span></li>" })</ol>")
            case "bubbles" where !items.isEmpty:
                return section("bubbles", "<div class=\"talk\">" + list { n, t in "<p class=\"say\" style=\"\(tone(n % 2 == 0 ? card : accent))\">\(rich(t))</p>" } + "</div>")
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
                strong = (layout == "statement" || i == copy.sections.count) && !before
                return "<section class=\"statement\(strong ? "" : " plain")\" style=\"\(tone(strong ? accent : calm))\">\(head)\(extra)</section>"
            }
        }

        var parts: [String] = []
        parts.append(block(d.hero, copy.productName, copy.headline, copy.subheadline, [], images["hero"].map { [$0.image] } ?? [], hero: true, 0))
        let marks = (copy.highlights ?? []).map(\.trimmed).filter { !$0.isEmpty }.prefix(4)
        if marks.count > 1 { parts.append("<section class=\"marks\" style=\"\(tone(deep))\">\(marks.map { "<span><i>✓</i>\(rich($0))</span>" }.joined())</section>") }
        var points = 0
        for (i, s) in copy.sections.enumerated() {
            if s.layout == "point" { points += 1 }
            let shown = s.scenes.indices.filter { images["\(i)-\($0)"] != nil }, pics = shown.compactMap { images["\(i)-\($0)"]?.image }
            // 빠진 사진이 있어도 설명이 다른 사진에 붙지 않게 한다.
            let items = photoLists.contains(s.layout) && !pics.isEmpty ? shown.map { s.items.indices.contains($0) ? s.items[$0] : "" } : s.items
            // 이미지가 하나만 남은 장면 모음은 한 장짜리 구성으로 보여 준다.
            let layout = ["scenes", "gallery", "detail"].contains(s.layout) && pics.count == 1 ? "frame" : ["size", "detail"].contains(s.layout) && pics.isEmpty ? "table" : s.layout
            parts.append(block(layout, s.layout == "point" ? String(format: "%02d", points) : s.label, s.title, s.body, items, pics, hero: false, i + 1))
        }
        let faqs = copy.faqs.filter { !$0.question.trimmed.isEmpty && !$0.answer.trimmed.isEmpty }
        if !faqs.isEmpty {
            parts.append("<section class=\"faq\" style=\"\(tone(surface));--card:\(page.hex)\"><h2>자주 묻는 <em>질문</em></h2>\(faqs.map { "<div class=\"qa\"><h3><b>Q</b>\(rich($0.question))</h3><p>\(rich($0.answer))</p></div>" }.joined())</section>")
        }
        var rows = [("상품명", copy.productName)]
        rows += copy.specs.filter { !$0.value.trimmed.isEmpty && $0.label.trimmed != "상품명" && !$0.label.contains("가격") && !$0.label.contains("판매가") }.map { ($0.label, $0.value) }
        parts.append("<section class=\"spec\" style=\"\(tone(page))\"><h2 class=\"solid\">상품 정보</h2><table>\(rows.map { "<tr><th>\(esc($0.0))</th><td>\(rich($0.1))</td></tr>" }.joined())</table></section>")
        if !info.shipping.trimmed.isEmpty {
            parts.append("<section class=\"ship\" style=\"\(tone(page))\"><h2 class=\"solid\">배송·교환 안내</h2><p>\(esc(info.shipping.trimmed))</p></section>")
        }
        if images.values.contains(where: \.staged) {
            parts.append("<section class=\"notice\" style=\"\(tone(page))\">이 페이지의 상품 이미지는 이해를 돕기 위해 AI로 연출했으며, 색감과 세부 모습이 실제 상품과 다를 수 있습니다. 함께 나온 소품은 상품에 포함되지 않습니다.</section>")
        }

        let radius = ["sharp": 0, "round": 48][d.shape] ?? 20
        // 글씨 느낌: 크기, 앞말 굵기, 강조한 말 굵기, 자간, 글꼴.
        let type: (h1: Int, h2: Int, weight: Int, strong: Int, spacing: String, family: String) = switch d.type {
        case "impact": (100, 70, 800, 900, "-.05em", gothic)
        case "elegant": (76, 58, 400, 400, "-.03em", "AppleMyungjo,\"Nanum Myeongjo\",serif")
        case "modern": (86, 64, 300, 800, "-.045em", gothic)
        case "cute": (92, 66, 400, 400, "-.01em", "\"BM JUA\",\"BM Jua\",\"BMJUA\",\(gothic)")
        default: (86, 64, 500, 800, "-.04em", gothic)
        }
        // 한 페이지 안에서는 글자를 한쪽으로만 맞춘다.
        let center = d.type != "modern"
        let soft = min(max(radius, 0), 36)
        return """
        <!DOCTYPE html>
        <html lang="ko"><head><meta charset="utf-8"><meta name="viewport" content="width=\(width)">
        <title>\(esc(copy.productName))</title>
        <style>
        *{box-sizing:border-box;margin:0;padding:0}
        html{-webkit-print-color-adjust:exact;print-color-adjust:exact}
        body{width:\(width)px;margin:0 auto;background:\(page.hex);font-family:\(gothic);font-size:31px;line-height:1.62;
          text-align:\(center ? "center" : "left");word-break:keep-all;overflow-wrap:anywhere;-webkit-font-smoothing:antialiased}
        section{padding:124px 60px;overflow:hidden;position:relative}
        img{display:block;width:100%;object-fit:cover}
        ul,ol{list-style:none}i,u{font-style:normal;text-decoration:none}
        h1,h2{font-family:\(type.family);font-weight:\(type.weight);letter-spacing:\(type.spacing);text-wrap:balance}
        h1{font-size:\(type.h1)px;line-height:1.2}h2{font-size:\(type.h2)px;line-height:1.3}
        .solid,h1 em,h2 em{font-weight:\(type.strong)}
        em{font-style:normal;font-weight:800;color:var(--hl)}
        /* 형광펜. 그러데이션으로 그리면 이미지로 바꿀 때 검게 나온다. */
        .body em,li em,p em{color:inherit;text-decoration:underline;text-decoration-color:var(--mk);text-decoration-thickness:.4em;text-underline-offset:-.22em;text-decoration-skip-ink:none}
        .body{margin-top:30px;color:var(--mute);text-wrap:pretty}.hero .body{font-size:35px;line-height:1.5}
        .body b{display:block;margin-bottom:8px;font-weight:700;color:var(--text)}
        .label{margin-bottom:20px;color:var(--hl);font-size:28px;font-weight:800;line-height:1.4}
        .bleed{padding:0}.bleed .text{padding:110px 56px 44px}.bleed.caption .text{padding:36px 56px 124px}
        .split{padding:0;display:grid;grid-template-columns:1fr 1fr;min-height:720px;text-align:left}
        .split .text{padding:80px 40px;align-self:center}.split .side{position:relative}.split .side img{position:absolute;inset:0;height:100%}
        .split h2{font-size:\(type.h2 * 4 / 5)px}.split .body{font-size:28px}
        .split.hero{min-height:1040px}.split.hero h1{font-size:\(type.h1 * 4 / 5)px}
        .overlap{padding:0 0 110px}.overlap .card{position:relative;margin:-56px 46px 0;padding:70px 50px;border-radius:\(radius)px}
        .frame{padding:0 0 124px}.frame .text{padding:124px 60px 60px}.frame>img{width:calc(100% - 120px);margin:0 60px;border-radius:\(soft)px}
        .circle img{width:640px;max-width:100%;margin:64px auto 0;border-radius:50%;border:14px solid var(--mk)}
        .slant{padding:0 0 110px}.slant .text{padding:124px 60px 60px}.slant img{clip-path:polygon(0 7%,100% 0,100% 93%,0 100%)}
        .set{display:grid;gap:52px 20px;margin-top:64px}.many .set{grid-template-columns:1fr 1fr}.odd .set figure:first-child{grid-column:1/-1}
        .set img{border-radius:\(soft)px}
        figcaption{margin-top:20px;font-size:30px;font-weight:700;line-height:1.4}
        .statement{padding:150px 60px}.statement h2{font-size:\(type.h2 * 12 / 10)px}.statement ul{margin-top:36px;font-weight:700}
        .plain{padding:124px 60px}
        .grid{display:grid;grid-template-columns:1fr 1fr;gap:18px;margin-top:60px}
        .grid div{padding:40px 30px;border-radius:\(soft)px;background:var(--card);font-size:34px;font-weight:800;line-height:1.36}
        .grid i{display:block;margin-bottom:14px;color:var(--hl);font-size:28px}.grid small{display:block;margin-bottom:4px;font-size:27px;font-weight:600;color:var(--mute)}
        .odd .grid div:first-child{grid-column:1/-1}
        .steps ol,.checks ul{margin-top:60px;display:grid;gap:16px;text-align:left}
        .steps li,.checks li{display:flex;align-items:center;gap:26px;padding:30px 34px;border-radius:\(soft)px;background:var(--card);font-size:33px;font-weight:700;line-height:1.4}
        .steps li b,.checks li i{flex:none;width:58px;height:58px;border-radius:50%;background:var(--hl);color:var(--hlt);font-size:31px;font-weight:900;line-height:58px;text-align:center}
        .say{width:fit-content;max-width:82%;margin-top:24px;padding:28px 38px;border-radius:38px 38px 38px 6px;font-size:33px;font-weight:700;line-height:1.42;text-align:left}
        .talk{margin-top:56px}
        .say:nth-of-type(even){margin-left:auto;border-radius:38px 38px 6px 38px}
        .stickers>div{margin-top:56px;display:flex;flex-wrap:wrap;gap:18px;justify-content:\(center ? "center" : "flex-start")}
        .stickers span{padding:20px 36px;border-radius:99px;border:3px solid var(--hl);background:var(--card);font-size:34px;font-weight:800;line-height:1.3}
        .vs{display:grid;grid-template-columns:1fr 1fr;gap:14px 0;margin-top:60px;text-align:center;line-height:1.4}
        .vs p{padding:22px 10px;font-size:29px;font-weight:700;color:var(--mute)}.vs p:nth-child(even){color:var(--hl);font-weight:800}
        .vs div{display:grid;place-content:center;min-height:132px;padding:24px 40px;background:var(--card);font-size:30px;font-weight:600;color:var(--mute);position:relative;border-radius:\(min(soft, 24))px 0 0 \(min(soft, 24))px}
        .vs div:nth-child(even){background:var(--hl);color:var(--hlt);font-weight:800;border-radius:0 \(min(soft, 24))px \(min(soft, 24))px 0}
        .vs div:nth-child(even)::before{content:"›";position:absolute;left:-28px;top:50%;width:56px;height:56px;margin-top:-28px;border-radius:50%;background:#fff;color:#222;font-size:40px;font-weight:700;line-height:48px;box-shadow:0 0 0 2px var(--line)}
        .vs em,.hero p em,.say em,.marks em{color:inherit;text-decoration:none}
        .number ul{margin-top:50px}.number li{padding:44px 0;border-top:2px solid var(--line)}.number li:last-child{padding-bottom:0}
        .number span{display:block;font-size:32px;font-weight:700}.number li b{display:block;margin-top:6px;font-size:52px;font-weight:800;line-height:1.15;color:var(--hl)}
        .number u{font-size:136px;font-weight:900;letter-spacing:-.05em}
        .marks{padding:44px 24px;display:flex}.marks span{flex:1;padding:4px 10px;text-align:center;font-size:28px;font-weight:700;line-height:1.36}
        .marks i{display:block;width:44px;height:44px;margin:0 auto 16px;border-radius:50%;background:var(--hl);color:var(--hlt);font-size:24px;line-height:44px}
        .no{display:inline-block;margin-bottom:26px;padding:10px 26px;border-radius:99px;background:var(--hl);color:var(--hlt);font-size:26px;font-weight:800;line-height:1.35;letter-spacing:.04em}
        .point img{margin:60px 0 52px;border-radius:\(soft)px}.point .body{margin-top:0}.point h2+.body{margin-top:34px}
        .ticks{margin-top:44px;padding:30px 36px;border-radius:\(soft)px;background:var(--card);text-align:left}
        .ticks li{display:flex;gap:18px;align-items:flex-start;padding:10px 0;font-size:31px;font-weight:700;line-height:1.42}
        .ticks i{flex:none;margin-top:2px;width:40px;height:40px;border-radius:50%;background:var(--hl);color:var(--hlt);font-size:23px;line-height:40px;text-align:center}
        .pair{display:grid;grid-template-columns:1fr 1fr;gap:44px 20px;margin-top:60px}.gallery.odd .pair figure:first-child{grid-column:1/-1}
        .pair img{border-radius:\(soft)px}
        .worn figure{margin-top:60px}.worn img{border-radius:\(soft)px}.worn figcaption{font-size:33px}
        .row{display:grid;grid-template-columns:1fr 1fr;gap:42px;align-items:center;margin-top:56px;text-align:left}.row:nth-of-type(even) img{order:2}
        .row img{border-radius:\(soft)px}.row b{color:var(--hl);font-size:30px;font-weight:900}.row h3{margin-top:4px;font-size:40px;font-weight:800;line-height:1.35}.row p{margin-top:12px;font-size:29px;line-height:1.55;color:var(--mute)}
        .chart{position:relative;margin-top:64px}.size .chart img{position:absolute;top:0;margin:0}.chart svg{position:absolute;left:0;top:0;overflow:visible;fill:none;stroke:var(--hl);stroke-width:4;stroke-linecap:round}
        .chart p{position:absolute;font-size:38px;font-weight:800;line-height:1.25;letter-spacing:-.02em}.chart small{display:block;font-size:26px;font-weight:600;color:var(--mute)}
        .size li{text-align:center}.size img{width:600px;margin:44px auto 0}
        .size ul{display:flex;flex-wrap:wrap;justify-content:\(center ? "center" : "flex-start");gap:16px;margin-top:44px}
        .size li{min-width:200px;padding:26px 30px;border:2px solid var(--line);border-radius:\(min(soft, 24))px;line-height:1.35}
        .size li span{display:block;font-size:26px;color:var(--mute)}.size li b{font-size:42px;font-weight:800}
        .qa{margin-top:20px;padding:36px 38px;border-radius:\(soft)px;background:var(--card);text-align:left}.faq h2{margin-bottom:56px}
        .qa h3{display:flex;gap:16px;font-size:33px;line-height:1.42;font-weight:800}.qa h3 b{color:var(--hl);font-weight:900}.qa p{margin-top:12px;font-size:30px;color:var(--mute)}
        .faq h2,.spec h2,.ship h2{font-size:54px}
        table{width:100%;border-collapse:collapse;margin-top:52px;font-size:29px;border-bottom:1px solid var(--line)}
        th,td{text-align:left;padding:25px 0;border-top:1px solid var(--line);vertical-align:top}
        th{width:200px;font-weight:600;color:var(--mute)}.info td{font-weight:700}
        .ship{padding-top:20px}.ship p{margin-top:28px;white-space:pre-line}
        .notice{padding:40px 60px 64px;font-size:21px;line-height:1.6;color:var(--mute)}
        </style></head><body>
        \(parts.filter { !$0.isEmpty }.joined(separator: "\n"))
        </body></html>
        """
    }

    private static let gothic = "\"Apple SD Gothic Neo\",\"Noto Sans KR\",\"Malgun Gothic\",sans-serif"

    private static func source(_ image: CGImage) -> String {
        "data:image/jpeg;base64," + (image.fitted(maxSide: 1600)?.jpeg(quality: 0.88) ?? Data()).base64EncodedString()
    }

    private static func esc(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    /// `*강조*`로 감싼 말을 강조색으로 보여 준다.
    private static func rich(_ text: String) -> String {
        esc(text.trimmed).replacing(#/\*([^*\n]+)\*/#) { "<em>\($0.output.1)</em>" }.replacingOccurrences(of: "*", with: "").replacingOccurrences(of: "\n", with: "<br>")
    }
}
