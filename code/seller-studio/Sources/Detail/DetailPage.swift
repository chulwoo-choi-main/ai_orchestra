import CoreGraphics
import Foundation

/// 상품마다 다른 상세페이지의 HTML을 만든다. 색, 글씨 느낌, 구역의 종류와 순서는 `DetailCopy`가 정한다.
enum DetailPage {
    /// 이미지가 들어가는 구성과, 만들 이미지의 가로÷세로 비율.
    static let imageLayouts: [String: CGFloat] = ["poster": 0.8, "caption": 0.8, "split": 0.62, "overlap": 1, "frame": 1.25, "circle": 1, "slant": 0.95, "scenes": 0.85, "point": 1, "gallery": 1, "worn": 0.85, "detail": 1, "process": 1, "size": 1]
    /// 사진마다 설명이 하나씩 붙는 구성.
    static let photoLists = ["scenes", "gallery", "worn", "detail", "process"]
    static let heroLayouts = ["poster", "caption", "split", "overlap", "circle", "slant", "frame"]
    static let itemLayouts = ["cards", "steps", "bubbles", "stickers", "checks", "compare", "number", "table"]
    static let layouts = ["poster", "caption", "split", "overlap", "frame", "circle", "slant", "scenes", "point", "gallery", "worn", "detail", "process", "size", "statement"] + itemLayouts

    static func html(copy: DetailCopy, info: ProductInfo, images: [String: Asset], width: Int) -> String {
        let palette = DetailPalette(copy.design)
        let look = copy.design.look ?? .init()
        var sections = DetailSections(palette: palette, width: width, look: look, last: copy.sections.count)
        var parts: [String] = []
        parts.append(sections.block(copy.design.hero, copy.productName, copy.headline, copy.subheadline, [], images["hero"].map { [$0.image] } ?? [], hero: true, 0))
        let marks = (copy.highlights ?? []).map(\.trimmed).filter { !$0.isEmpty }.prefix(4)
        let ground = ["strip", "late"].contains(look.marks) ? palette.deep : look.marks == "band" ? palette.accent : palette.page
        let strip = marks.count < 2 ? "" : "<section class=\"marks\" style=\"\(palette.tone(ground))\">\(marks.map { "<span><i>✓</i>\(HTMLText.rich($0))</span>" }.joined())</section>"
        // 장점 띠는 첫 화면 바로 아래나, 이야기가 조금 나온 뒤에 놓는다.
        if look.marks != "late" { parts.append(strip) }
        var points = 0
        for (i, s) in copy.sections.enumerated() {
            if s.layout == "point" { points += 1 }
            let shown = s.scenes.indices.filter { images["\(i)-\($0)"] != nil }, pics = shown.compactMap { images["\(i)-\($0)"]?.image }
            if i == 3, look.marks == "late" { parts.append(strip) }
            // 쓰는 모습을 보여 줄 사진이 모두 빠졌으면 사진 설명만 남으므로 구역을 뺀다.
            if pics.isEmpty, ["worn", "scenes"].contains(s.layout), images.count > 3 { continue }
            // 빠진 사진이 있어도 설명이 다른 사진에 붙지 않게 한다.
            let items = photoLists.contains(s.layout) && !pics.isEmpty ? shown.map { s.items.indices.contains($0) ? s.items[$0] : "" } : s.items
            // 이미지가 하나만 남은 장면 모음은 한 장짜리 구성으로 보여 준다.
            let layout = ["scenes", "gallery", "detail", "process"].contains(s.layout) && pics.count == 1 ? "frame" : ["size", "detail"].contains(s.layout) && pics.isEmpty ? "table" : s.layout
            parts.append(sections.block(layout, s.layout == "point" ? String(format: "%02d", points) : s.label, s.title, s.body, items, pics, hero: false, i + 1))
        }
        if copy.sections.count <= 3, look.marks == "late" { parts.append(strip) }
        let faqs = copy.faqs.filter { !$0.question.trimmed.isEmpty && !$0.answer.trimmed.isEmpty }
        if !faqs.isEmpty {
            parts.append("<section class=\"faq\" style=\"\(palette.tone(palette.surface));--card:\(palette.page.hex)\"><h2>자주 묻는 <em>질문</em></h2>\(faqs.map { "<div class=\"qa\"><h3><b>Q</b>\(HTMLText.rich($0.question))</h3><p>\(HTMLText.rich($0.answer))</p></div>" }.joined())</section>")
        }
        var rows = [("상품명", copy.productName)]
        rows += copy.specs.filter { !$0.value.trimmed.isEmpty && $0.label.trimmed != "상품명" && !$0.label.contains("가격") && !$0.label.contains("판매가") }.map { ($0.label, $0.value) }
        parts.append("<section class=\"spec\" style=\"\(palette.tone(palette.page))\"><h2 class=\"solid\">상품 정보</h2><table>\(rows.map { "<tr><th>\(HTMLText.esc($0.0))</th><td>\(HTMLText.rich($0.1))</td></tr>" }.joined())</table></section>")
        if !info.shipping.trimmed.isEmpty {
            parts.append("<section class=\"ship\" style=\"\(palette.tone(palette.page))\"><h2 class=\"solid\">배송·교환 안내</h2><p>\(HTMLText.esc(info.shipping.trimmed))</p></section>")
        }
        let retouched = PhotoCleaner.isUsed(copy.checkItems) ? "상품 사진 일부는 이물질이나 포장 비닐을 AI로 지워 보정했습니다." : ""
        if !images.values.contains(where: \.staged) {
            if !retouched.isEmpty { parts.append("<section class=\"notice\" style=\"\(palette.tone(palette.page))\">\(retouched)</section>") }
        } else {
            parts.append("<section class=\"notice\" style=\"\(palette.tone(palette.page))\">\(images.values.contains { !$0.staged } ? "실제 상품 사진과 함께 넣은 일부 이미지는" : "이 페이지의 상품 이미지는") 이해를 돕기 위해 AI로 연출했으며, 색감과 세부 모습이 실제 상품과 다를 수 있습니다. 함께 나온 소품은 상품에 포함되지 않습니다. \(retouched)</section>")
        }

        return """
        <!DOCTYPE html>
        <html lang="ko"><head><meta charset="utf-8"><meta name="viewport" content="width=\(width)">
        <title>\(HTMLText.esc(copy.productName))</title>
        <style>
        \(DetailStyle.css(copy.design, page: palette.page.hex, width: width))
        </style></head><body class="\(look.classes)">
        \(parts.filter { !$0.isEmpty }.joined(separator: "\n"))
        </body></html>
        """
    }
}
