import AppKit

/// 상품마다 다른 상세페이지의 HTML을 만든다. 색, 글씨 느낌, 구역의 종류와 순서는 `DetailCopy`가 정한다.
enum DetailPage {
    /// 이미지가 들어가는 구성과, 만들 이미지의 가로÷세로 비율.
    static let imageLayouts: [String: CGFloat] = ["poster": 0.8, "caption": 0.8, "split": 0.62, "overlap": 1, "frame": 1.25, "circle": 1, "slant": 0.95, "scenes": 0.85]
    static let heroLayouts = ["poster", "caption", "split", "overlap", "circle", "slant", "frame"]
    static let itemLayouts = ["cards", "steps", "bubbles", "stickers", "checks", "ticker"]
    static let layouts = ["poster", "caption", "split", "overlap", "frame", "circle", "slant", "scenes", "statement"] + itemLayouts

    static func html(copy: DetailCopy, info: ProductInfo, images: [String: Asset], width: Int) -> String {
        let d = copy.design
        let accent = RGB(hex: d.accent) ?? RGB.ink, page = RGB(hex: d.background) ?? .white
        let pop = RGB(hex: d.pop) ?? accent.mixed(.white, 0.7), surface = RGB(hex: d.surface) ?? accent.mixed(.white, 0.9)
        let deep = accent.mixed(.ink, 0.78)

        /// 바탕색에 맞춰 글자색과 강조색을 읽히는 색으로 정한다.
        func tone(_ bg: RGB) -> String {
            let text = bg.textColor
            let same = bg.contrast(accent) < 1.6
            let mark = (same || bg.luminance < 0.12 ? pop : accent).readable(on: bg)
            return "background:\(bg.hex);color:\(text.hex);--hl:\(mark.hex);--hlt:\(mark.textColor.hex);--mute:\(text.mixed(bg, 0.25).hex);--line:\(text.mixed(bg, 0.78).hex)"
        }
        func heading(_ label: String, _ title: String, _ body: String, hero: Bool) -> String {
            (label.trimmed.isEmpty ? "" : "<p class=\"label\">\(esc(label))</p>")
                + (title.trimmed.isEmpty ? "" : hero ? "<h1>\(rich(title))</h1>" : "<h2>\(rich(title))</h2>")
                + (body.trimmed.isEmpty ? "" : "<p class=\"body\">\(rich(body))</p>")
        }
        func img(_ image: CGImage, _ ratio: CGFloat, exact: Bool = false, _ cls: String = "") -> String {
            let crop = ShortsRenderer.productCrop(image, preferred: ratio, closest: 1)
            let cut = image.cropping(to: crop) ?? image
            let shown = exact ? ratio : CGFloat(cut.width) / CGFloat(cut.height)
            return "<img class=\"\(cls)\" alt=\"\" style=\"aspect-ratio:\(String(format: "%.3f", shown))\" src=\"\(source(cut))\">"
        }

        func block(_ layout: String, _ label: String, _ title: String, _ body: String, _ items: [String], _ pics: [CGImage], hero: Bool, _ i: Int) -> String {
            let head = heading(label, title, body, hero: hero)
            let calm = i % 2 == 0 ? page : surface
            let kind = hero ? " hero" : ""
            guard let pic = pics.first else { return textBlock(layout, head, items, i) }
            let ratio = imageLayouts[layout] ?? 1
            switch layout {
            case "poster", "caption":
                // 글자는 사진 가장자리 색으로 이어진 바탕에 놓는다. 상품과 글자가 겹치지 않는다.
                let crop = ShortsRenderer.productCrop(pic, preferred: ratio, closest: 1)
                let cut = pic.cropping(to: crop) ?? pic
                let top = layout == "poster", edge = cut.edgeColor(top: top)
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
                return "<section class=\"circle\(kind)\" style=\"\(tone(hero ? pop : accent))\">\(head)\(img(pic, 1, exact: true))</section>"
            case "slant":
                return "<section class=\"slant\(kind)\" style=\"\(tone(hero ? accent : deep))\"><div class=\"text\">\(head)</div>\(img(pic, ratio))</section>"
            case "scenes":
                let figures = pics.enumerated().map { n, p in
                    "<figure>\(img(p, ratio))\(items.indices.contains(n) ? "<figcaption>\(rich(items[n]))</figcaption>" : "")</figure>"
                }.joined()
                return "<section class=\"scenes\" style=\"\(tone(calm))\">\(head)\(figures)</section>"
            default:
                return "<section class=\"frame\(kind)\" style=\"\(tone(calm))\"><div class=\"text\">\(head)</div>\(img(pic, ratio))</section>"
            }
        }

        func textBlock(_ layout: String, _ head: String, _ raw: [String], _ i: Int) -> String {
            let items = raw.map(\.trimmed).filter { !$0.isEmpty }
            let calm = i % 2 == 0 ? page : surface
            func list(_ body: (Int, String) -> String) -> String { items.enumerated().map { body($0.offset, rich($0.element)) }.joined() }
            if items.isEmpty && head.isEmpty { return "" }
            switch layout {
            case "cards" where !items.isEmpty:
                let cells = list { n, t in "<div style=\"\(tone(n % 3 == 0 ? accent : n % 3 == 1 ? pop : deep))\">\(t)</div>" }
                return "<section class=\"cards\(items.count % 2 == 1 ? " odd" : "")\" style=\"\(tone(calm))\">\(head)<div class=\"grid\">\(cells)</div></section>"
            case "steps" where !items.isEmpty:
                return "<section class=\"steps\" style=\"\(tone(calm))\">\(head)<ol>\(list { n, t in "<li><b>\(n + 1)</b><span>\(t)</span></li>" })</ol></section>"
            case "bubbles" where !items.isEmpty:
                return "<section class=\"bubbles\" style=\"\(tone(surface))\">\(head)\(list { n, t in "<p class=\"say\" style=\"\(tone(n % 2 == 0 ? page : accent))\">\(t)</p>" })</section>"
            case "stickers" where !items.isEmpty:
                let turns = [-4, 3, -2, 5, -3]
                return "<section class=\"stickers\" style=\"\(tone(calm))\">\(head)<div>\(list { n, t in "<span style=\"\(tone([accent, pop, deep][n % 3]));transform:rotate(\(turns[n % 5])deg)\">\(t)</span>" })</div></section>"
            case "checks" where !items.isEmpty:
                return "<section class=\"checks\" style=\"\(tone(deep))\">\(head)<ul>\(list { _, t in "<li><i>✓</i><span>\(t)</span></li>" })</ul></section>"
            case "ticker" where !items.isEmpty:
                let words = Array(repeating: items.map { rich($0) }.joined(separator: " ✦ "), count: 6).joined(separator: " ✦ ")
                return "<section class=\"ticker\" style=\"\(tone(calm))\">\(head.isEmpty ? "" : "<div class=\"text\">\(head)</div>")<div class=\"band\" style=\"\(tone(accent))\">\(words)</div><div class=\"band back\" style=\"\(tone(pop))\">\(words)</div></section>"
            default:
                let extra = items.isEmpty ? "" : "<ul>\(list { _, t in "<li>\(t)</li>" })</ul>"
                // 사진 자리가 글로 바뀌어도 같은 모양이 이어지지 않게 한다.
                let quiet = layout != "statement" && i % 3 != 0
                return "<section class=\"statement\(quiet ? " plain" : "")\" style=\"\(tone(quiet ? calm : i % 2 == 0 ? accent : pop))\">\(head)\(extra)</section>"
            }
        }

        var parts: [String] = []
        parts.append(block(d.hero, copy.productName, copy.headline, copy.subheadline, [], images["hero"].map { [$0.image] } ?? [], hero: true, 0))
        for (i, s) in copy.sections.enumerated() {
            let pics = s.scenes.indices.compactMap { images["\(i)-\($0)"]?.image }
            // 이미지가 하나만 남은 장면 모음은 한 장짜리 구성으로 보여 준다.
            let layout = s.layout == "scenes" && pics.count == 1 ? "frame" : s.layout
            parts.append(block(layout, s.label, s.title, s.body, s.items, pics, hero: false, i + 1))
        }
        let faqs = copy.faqs.filter { !$0.question.trimmed.isEmpty && !$0.answer.trimmed.isEmpty }
        if !faqs.isEmpty {
            parts.append("<section class=\"faq\" style=\"\(tone(surface))\"><h2>궁금한 점, 바로 답해요</h2>\(faqs.map { "<h3><b>Q</b>\(rich($0.question))</h3><p>\(rich($0.answer))</p>" }.joined())</section>")
        }
        var rows = [("상품명", copy.productName)]
        if !info.displayPrice.isEmpty { rows.append(("가격", info.displayPrice)) }
        rows += copy.specs.filter { !$0.value.trimmed.isEmpty && !["상품명", "가격"].contains($0.label.trimmed) }.map { ($0.label, $0.value) }
        parts.append("<section class=\"spec\" style=\"\(tone(page))\"><h2>상품 정보</h2><table>\(rows.map { "<tr><th>\(esc($0.0))</th><td>\(rich($0.1))</td></tr>" }.joined())</table></section>")
        if !info.shipping.trimmed.isEmpty {
            parts.append("<section class=\"ship\" style=\"\(tone(page))\"><h2>배송·교환 안내</h2><p>\(esc(info.shipping.trimmed))</p></section>")
        }
        if images.values.contains(where: \.staged) {
            parts.append("<section class=\"notice\" style=\"\(tone(page))\">이 페이지의 상품 이미지는 이해를 돕기 위해 AI로 연출했으며, 색감과 세부 모습이 실제 상품과 다를 수 있습니다. 함께 나온 소품은 상품에 포함되지 않습니다.</section>")
        }

        let radius = ["sharp": 0, "round": 48][d.shape] ?? 20
        // 글씨 느낌: 크기, 굵기, 자간, 글꼴.
        let type: (h1: Int, h2: Int, weight: Int, strong: Int, spacing: String, family: String) = switch d.type {
        case "impact": (98, 68, 900, 900, "-.055em", gothic)
        case "elegant": (72, 52, 400, 400, "-.03em", "AppleMyungjo,\"Nanum Myeongjo\",serif")
        case "modern": (80, 56, 300, 800, "-.045em", gothic)
        default: (78, 56, 700, 800, "-.03em", gothic)
        }
        return """
        <!DOCTYPE html>
        <html lang="ko"><head><meta charset="utf-8"><meta name="viewport" content="width=\(width)">
        <title>\(esc(copy.productName))</title>
        <style>
        *{box-sizing:border-box;margin:0;padding:0}
        html{-webkit-print-color-adjust:exact;print-color-adjust:exact}
        body{width:\(width)px;margin:0 auto;background:\(page.hex);font-family:\(gothic);font-size:29px;line-height:1.65;
          word-break:keep-all;overflow-wrap:anywhere;-webkit-font-smoothing:antialiased}
        section{padding:110px 60px;overflow:hidden;position:relative}
        img{display:block;width:100%;object-fit:cover}
        h1,h2{font-family:\(type.family);font-weight:\(type.weight);letter-spacing:\(type.spacing);text-wrap:balance}
        h1{font-size:\(type.h1)px;line-height:1.16}h2{font-size:\(type.h2)px;line-height:1.26}
        em{font-style:normal;font-weight:\(type.strong);color:var(--hl)}
        .body em,li em,p em{font-weight:800}
        .body{margin-top:26px;color:var(--mute);text-wrap:pretty}.hero .body{font-size:33px;line-height:1.5}
        .label{display:inline-block;margin-bottom:26px;padding:9px 22px;border-radius:\(min(radius, 30))px;background:var(--hl);color:var(--hlt);font-size:25px;font-weight:700;line-height:1.4}
        .bleed{padding:0;text-align:center}.bleed .text{padding:96px 56px 40px}.bleed.caption .text{padding:36px 56px 110px}
        .split{padding:0;display:grid;grid-template-columns:1fr 1fr;min-height:720px}
        .split .text{padding:80px 42px;align-self:center}.split .side{position:relative}.split .side img{position:absolute;inset:0;height:100%}
        .split h2{font-size:\(type.h2 * 4 / 5)px}.split .body{font-size:26px}
        .split.hero{min-height:1040px}.split.hero h1{font-size:\(type.h1 * 4 / 5)px}.split.hero .text{align-self:end;padding-bottom:110px}
        .overlap{padding:0 0 90px}.overlap .card{position:relative;margin:-120px 46px 0;padding:64px 52px;border-radius:\(radius)px}
        .frame{padding:0 0 110px}.frame .text{padding:104px 60px 60px}.frame>img{width:calc(100% - 120px);margin:0 60px;border-radius:\(radius)px}
        .frame.hero .text{text-align:center}
        .circle{text-align:center}.circle img{width:640px;max-width:100%;margin:64px auto 0;border-radius:50%;border:18px solid var(--hl)}
        .slant{padding:0 0 70px}.slant .text{padding:104px 60px 64px}.slant img{clip-path:polygon(0 9%,100% 0,100% 91%,0 100%)}
        .scenes figure{width:68%;margin-top:56px}.scenes figure:nth-of-type(even){margin-left:auto}
        .scenes img{border-radius:\(radius)px}.scenes figcaption{margin-top:20px;font-size:32px;font-weight:700;line-height:1.4}
        .scenes figure:nth-of-type(even) figcaption{text-align:right}
        .statement{padding:150px 60px;text-align:center}.statement h2{font-size:\(type.h2 * 13 / 10)px}
        .statement ul{list-style:none;margin-top:36px;font-weight:700}
        .plain{padding:110px 60px;text-align:left}.plain h2{font-size:\(type.h2 * 11 / 10)px}
        .grid{display:grid;grid-template-columns:1fr 1fr;gap:16px;margin-top:52px}
        .grid div{min-height:210px;padding:34px;border-radius:\(radius)px;font-size:35px;font-weight:800;line-height:1.35;display:flex;align-items:flex-end}
        .odd .grid div:first-child{grid-column:1/-1}.grid em{color:inherit}
        .steps ol{list-style:none;margin-top:44px}.steps li{display:flex;align-items:center;gap:34px;padding:30px 0;border-top:2px solid var(--line);font-size:34px;font-weight:700;line-height:1.4}
        .steps b{flex:none;width:92px;font-size:88px;font-weight:900;line-height:1;color:var(--hl)}
        .say{width:fit-content;max-width:80%;margin-top:26px;padding:26px 36px;border-radius:36px 36px 36px 6px;font-size:32px;font-weight:600;line-height:1.45}
        .say:nth-of-type(even){margin-left:auto;border-radius:36px 36px 6px 36px}.say em{color:inherit}
        .stickers{text-align:center}.stickers>div{margin-top:56px;display:flex;flex-wrap:wrap;justify-content:center;gap:26px 18px}
        .stickers span{padding:20px 34px;border-radius:\(max(radius, 10))px;font-size:36px;font-weight:800;line-height:1.3}.stickers span em{color:inherit}
        .checks ul{list-style:none;margin-top:44px}.checks li{display:flex;gap:24px;align-items:center;padding:24px 0;font-size:34px;font-weight:600;line-height:1.4;border-top:1px solid var(--line)}
        .checks i{flex:none;width:56px;height:56px;border-radius:50%;background:var(--hl);color:var(--hlt);font-style:normal;font-weight:900;font-size:32px;line-height:56px;text-align:center}
        .ticker{padding:70px 0 90px}.ticker .text{padding:30px 60px 70px;text-align:center}
        .band{width:112%;margin-left:-6%;padding:22px 0;white-space:nowrap;overflow:hidden;font-size:42px;font-weight:900;line-height:1.3;transform:rotate(-3deg)}
        .band.back{transform:rotate(2deg);margin-top:-6px}.band em{color:inherit}
        h3{font-size:32px;line-height:1.45;font-weight:700;margin-top:48px;display:flex;gap:16px}h3 b{color:var(--hl);font-weight:900}
        .faq h3+p{margin-top:10px;color:var(--mute)}
        .faq h2,.spec h2,.ship h2{font-size:46px}
        table{width:100%;border-collapse:collapse;margin-top:44px;font-size:27px}
        th,td{text-align:left;padding:24px 0;border-top:1px solid var(--line);vertical-align:top}
        th{width:190px;font-weight:600;color:var(--mute)}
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
        esc(text.trimmed).replacing(#/\*([^*\n]+)\*/#) { "<em>\($0.output.1)</em>" }.replacingOccurrences(of: "*", with: "")
    }
}
