import AppKit
import WebKit

/// 상세페이지 HTML을 만들고 이미지로 저장한다.
enum DetailPage {
    static func html(copy: DetailCopy, info: ProductInfo, assets: [Asset], width: Int) -> String {
        let accent = RGB(hex: copy.accentColor) ?? RGB.dominant(in: assets[0].image)
        let real = assets.indices.filter { !assets[$0].staged }, staged = assets.indices.filter { assets[$0].staged }
        // 사진은 CSS에 한 번만 담고 여러 번 쓴다.
        let photoCSS = assets.enumerated().map { i, asset in
            let data = asset.image.fitted(maxSide: 1600)?.jpeg(quality: 0.88) ?? Data()
            return ".p\(i + 1){background-image:url(data:image/jpeg;base64,\(data.base64EncodedString()))}"
        }.joined(separator: "\n")
        var used: [Int: Int] = [:]
        func photo(_ number: Int) -> String {
            // 이미 쓴 사진이면 아직 쓰지 않은 사진을 먼저 쓴다.
            // 연출 이미지를 앞세운다. 실제 사진은 '실제 상품 사진'에서 모두 보여 준다.
            var n = min(max(1, number), assets.count)
            if let fresh = staged.first(where: { used[$0 + 1] == nil }) {
                if !assets[n - 1].staged || used[n] != nil { n = fresh + 1 }
            } else if used[n] != nil, let fresh = real.first(where: { used[$0 + 1] == nil }) { n = fresh + 1 }
            let repeats = used[n, default: 0]
            used[n] = repeats + 1
            let ratio = min(1.4, max(0.8, Double(assets[n - 1].image.width) / Double(assets[n - 1].image.height)))
            // 같은 사진이 다시 나오면 다른 부분을 가까이 보여 준다.
            let views = ["cover;background-position:50% 60%", "165%;background-position:35% 55%", "190%;background-position:65% 40%", "140%;background-position:50% 65%"]
            let size = repeats == 0 ? views[0] : views[(repeats - 1) % 3 + 1]
            return "<div class=\"photo p\(n)\" style=\"aspect-ratio:\(String(format: "%.3f", ratio));background-size:\(size)\"></div>"
        }

        var parts: [String] = []
        let sub = copy.subheadline.trimmed.isEmpty ? "" : "<p class=\"sub\">\(esc(copy.subheadline))</p>"
        let title = "<p class=\"name\">\(esc(copy.productName))</p><h1>\(esc(copy.headline))</h1>\(sub)"
        if let first = staged.first {
            used[first + 1] = 1
            let cover = makeCover(assets[first].image)
            parts.append("<section class=\"cover\" style=\"color:\(cover.light ? RGB.ink.hex : "#fff");background-image:url(\(cover.source))\">\(title)</section>")
        } else {
            parts.append("<section class=\"hero\"><div class=\"text\">\(title)</div>\(photo(1))</section>")
        }
        let marks = copy.highlights.map(\.trimmed).filter { !$0.isEmpty }.prefix(3)
        if !marks.isEmpty {
            parts.append("<section class=\"marks\">\(marks.map { "<div>\(esc($0))</div>" }.joined())</section>")
        }
        if !copy.empathyTitle.trimmed.isEmpty || !copy.empathyBody.trimmed.isEmpty {
            parts.append("<section class=\"empathy\"><h2>\(esc(copy.empathyTitle))</h2><p>\(esc(copy.empathyBody))</p></section>")
        }
        for (i, point) in copy.points.enumerated() where !point.title.trimmed.isEmpty {
            let text = "<div class=\"text\"><h2>\(esc(point.title))</h2>\(point.body.trimmed.isEmpty ? "" : "<p>\(esc(point.body))</p>")</div>"
            // 두 번째 장점은 사진을 먼저 보여 주어 흐름에 변화를 준다.
            parts.append(i % 2 == 1 ? "<section class=\"point tint\">\(photo(point.photo))\(text)</section>"
                                    : "<section class=\"point\">\(text)<div class=\"inset\">\(photo(point.photo))</div></section>")
        }
        let people = copy.recommendedFor.map(\.trimmed).filter { !$0.isEmpty }
        if !people.isEmpty {
            parts.append("<section class=\"for\"><h2>이런 분께 추천해요</h2><ul>\(people.map { "<li>\(esc($0))</li>" }.joined())</ul></section>")
        }
        if real.count > 1 || !staged.isEmpty {
            let odd = real.count % 2 == 1
            let cells = real.enumerated().map { "<div class=\"cell p\($0.element + 1)\(odd && $0.offset == 0 ? " wide" : "")\"></div>" }.joined()
            parts.append("<section class=\"gallery\"><h2>실제 상품 사진</h2><div class=\"grid\">\(cells)</div></section>")
        }
        let faqs = copy.faqs.filter { !$0.question.trimmed.isEmpty && !$0.answer.trimmed.isEmpty }
        if !faqs.isEmpty {
            parts.append("<section class=\"faq tint\"><h2>자주 묻는 질문</h2>\(faqs.map { "<h3>\(esc($0.question))</h3><p>\(esc($0.answer))</p>" }.joined())</section>")
        }
        var rows = [("상품명", copy.productName)]
        if !info.displayPrice.isEmpty { rows.append(("가격", info.displayPrice)) }
        rows += copy.specs.filter { !$0.value.trimmed.isEmpty && !["상품명", "가격"].contains($0.label.trimmed) }.map { ($0.label, $0.value) }
        parts.append("<section class=\"spec\"><h2>상품 정보</h2><table>\(rows.map { "<tr><th>\(esc($0.0))</th><td>\(esc($0.1))</td></tr>" }.joined())</table></section>")
        if !info.shipping.trimmed.isEmpty {
            parts.append("<section class=\"ship\"><h2>배송·교환 안내</h2><p>\(esc(info.shipping.trimmed))</p></section>")
        }
        if !staged.isEmpty {
            parts.append("<section class=\"notice\">일부 이미지는 상품의 이해를 돕기 위해 AI로 연출했으며 실제 상품과 다를 수 있습니다. 실제 모습은 '실제 상품 사진'에서 확인해 주세요. 연출 이미지의 소품은 상품에 포함되지 않습니다.</section>")
        }

        // 분위기에 따라 바탕색과 글자색이 달라진다.
        let ink = RGB.ink
        let theme: (page: RGB, tint: RGB, deep: RGB) = switch copy.mood {
        case "warm": (RGB(hex: "#FCF8F1")!, RGB(hex: "#F3EADB")!, RGB(hex: "#3A2E25")!)
        case "bold": (RGB(hex: "#14161B")!, RGB(hex: "#20242C")!, accent)
        default: (.white, accent.mixed(.white, 0.91), ink)
        }
        let text = theme.page.textColor, muted = text.mixed(theme.page, 0.32), line = text.mixed(theme.page, 0.82)
        return """
        <!DOCTYPE html>
        <html lang="ko"><head><meta charset="utf-8"><meta name="viewport" content="width=\(width)">
        <title>\(esc(copy.productName))</title>
        <style>
        *{box-sizing:border-box;margin:0;padding:0}
        html{-webkit-print-color-adjust:exact;print-color-adjust:exact}
        body{width:\(width)px;margin:0 auto;background:\(theme.page.hex);color:\(text.hex);
          font-family:"Apple SD Gothic Neo","Noto Sans KR","Malgun Gothic",sans-serif;font-size:28px;line-height:1.7;
          word-break:keep-all;overflow-wrap:anywhere;-webkit-font-smoothing:antialiased}
        section{padding:110px 60px;overflow:hidden}
        h1{font-size:76px;line-height:1.22;font-weight:800;letter-spacing:-.035em;text-wrap:balance}
        h2{font-size:52px;line-height:1.3;font-weight:800;letter-spacing:-.03em;text-wrap:balance}
        .photo,.cover{background-repeat:no-repeat}
        .photo{width:100%}
        .cover{padding:104px 60px;aspect-ratio:.64;background-size:cover;background-position:center;text-align:center}
        .name{font-weight:700;font-size:29px;margin-bottom:20px}
        .sub{margin-top:26px;font-size:31px}
        .hero{padding:0}.hero .text{padding:104px 60px 76px;text-align:center}
        .hero .name{color:\(accent.readable(on: theme.page).hex)}.hero .sub{color:\(muted.hex)}
        .marks{display:flex;padding:58px 40px;background:\(accent.hex);color:\(accent.textColor.hex)}
        .marks div{flex:1;padding:6px 20px;text-align:center;font-size:32px;font-weight:700;line-height:1.35;display:flex;align-items:center;justify-content:center}
        .marks div+div{border-left:1px solid color-mix(in srgb,currentColor 35%,transparent)}
        .empathy{text-align:center;padding:140px 80px}
        .empathy p{margin-top:30px;color:\(muted.hex)}
        .point{padding:0}.point .text{padding:104px 60px 60px}
        .point h2{color:\(accent.readable(on: theme.page).hex)}.point p{margin-top:24px}
        .tint{background:\(theme.tint.hex)}
        .tint .text{padding:72px 60px 110px}.point.tint h2{color:\(accent.readable(on: theme.tint).hex)}
        .inset{padding:0 60px 110px}.inset .photo{border-radius:20px}
        .for{background:\(theme.deep.hex);color:\(theme.deep.textColor.hex)}
        .for ul{list-style:none;margin-top:44px}
        .for li{padding:26px 0;font-size:32px;font-weight:600;line-height:1.45;border-top:1px solid color-mix(in srgb,currentColor 28%,transparent)}
        .grid{display:grid;grid-template-columns:1fr 1fr;gap:16px;margin-top:48px}
        .cell{aspect-ratio:1;background-size:cover;background-position:center;border-radius:14px}
        .wide{grid-column:1/-1;aspect-ratio:1.35}
        h3{font-size:32px;line-height:1.45;font-weight:700;margin-top:48px}
        .faq h3+p{margin-top:10px}
        table{width:100%;border-collapse:collapse;margin-top:44px;font-size:27px}
        th,td{text-align:left;padding:24px 0;border-top:1px solid \(line.hex);vertical-align:top}
        th{width:190px;font-weight:600;color:\(muted.hex)}
        .ship{padding-top:20px}.ship p{margin-top:28px;white-space:pre-line}
        .notice{padding:40px 60px 64px;font-size:21px;line-height:1.6;color:\(muted.hex)}
        \(photoCSS)
        </style></head><body>
        \(parts.joined(separator: "\n"))
        </body></html>
        """
    }

    /// 첫 화면 사진에 글자용 막을 미리 입힌다. CSS의 반투명 막은 이미지로 바꿀 때 검게 나온다.
    private static func makeCover(_ image: CGImage) -> (source: String, light: Bool) {
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let size = w / h > 0.64 ? CGSize(width: h * 0.64, height: h) : CGSize(width: w, height: w / 0.64)
        let crop = image.cropping(to: CGRect(x: (w - size.width) / 2, y: (h - size.height) / 2, width: size.width, height: size.height)) ?? image
        let light = (crop.cropping(to: CGRect(x: 0, y: 0, width: crop.width, height: crop.height * 35 / 100))?.brightness ?? 0) > 0.62
        let result: CGImage
        if let ctx = makeContext(crop.width, crop.height) {
            ctx.draw(crop, in: CGRect(x: 0, y: 0, width: crop.width, height: crop.height))
            CGImage.veil(ctx, light: light, height: CGFloat(crop.height))
            result = ctx.makeImage() ?? crop
        } else { result = crop }
        return ("data:image/jpeg;base64," + (result.jpeg(quality: 0.9) ?? Data()).base64EncodedString(), light)
    }

    private static func esc(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
}

@MainActor
final class DetailRenderer: NSObject, WKNavigationDelegate {
    private var loaded: CheckedContinuation<Void, Error>?

    /// 폴더 안에 HTML, 전체 이미지, 구역별 이미지를 저장한다.
    func render(html: String, width: Int, to folder: URL) async throws {
        let page = folder.appendingPathComponent("상세페이지.html")
        try html.write(to: page, atomically: true, encoding: .utf8)

        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: width, height: 1200))
        web.navigationDelegate = self
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            loaded = c
            web.loadFileURL(page, allowingReadAccessTo: folder)
        }
        try Task.checkCancellation()
        // 구역 경계가 소수점이면 이미지 사이에 선이 보이므로 높이를 정수로 맞춘다.
        let result = try await web.evaluateJavaScript("""
        [...document.querySelectorAll('section')].map(s => { const h = Math.ceil(s.getBoundingClientRect().height); s.style.height = h + 'px'; return h; })
        """)
        guard let heights = (result as? [NSNumber])?.map(\.intValue), !heights.isEmpty else { throw AppError("상세페이지 크기를 재지 못했어요.") }
        let total = heights.reduce(0, +)
        web.frame.size.height = CGFloat(total)

        // 화면에 보이지 않는 긴 페이지도 빠짐없이 담기도록 PDF를 거쳐 이미지로 바꾼다.
        let config = WKPDFConfiguration()
        config.rect = CGRect(x: 0, y: 0, width: width, height: total)
        let data = try await web.pdf(configuration: config)
        guard let provider = CGDataProvider(data: data as CFData), let pdf = CGPDFDocument(provider), pdf.numberOfPages > 0 else {
            throw AppError("상세페이지를 이미지로 바꾸지 못했어요.")
        }
        guard let ctx = makeContext(width, total) else { throw AppError("상세페이지가 너무 길어 이미지로 만들지 못했어요.") }
        ctx.setFillColor(.white)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: total))
        ctx.interpolationQuality = .high
        var top = CGFloat(total)
        for number in 1...pdf.numberOfPages {
            guard let sheet = pdf.page(at: number) else { continue }
            let box = sheet.getBoxRect(.mediaBox), scale = CGFloat(width) / box.width
            top -= box.height * scale
            ctx.saveGState()
            ctx.translateBy(x: 0, y: top)
            ctx.scaleBy(x: scale, y: scale)
            ctx.translateBy(x: -box.minX, y: -box.minY)
            ctx.drawPDFPage(sheet)
            ctx.restoreGState()
        }
        guard let whole = ctx.makeImage() else { throw AppError("상세페이지를 이미지로 바꾸지 못했어요.") }
        try save(whole, to: folder.appendingPathComponent("상세페이지_전체.jpg"))

        let slices = folder.appendingPathComponent("나눠 올리기")
        try FileManager.default.createDirectory(at: slices, withIntermediateDirectories: true)
        var y = 0
        for (i, height) in heights.enumerated() {
            try Task.checkCancellation()
            if let part = whole.cropping(to: CGRect(x: 0, y: y, width: width, height: height)) {
                try save(part, to: slices.appendingPathComponent(String(format: "%02d.jpg", i + 1)))
            }
            y += height
        }
    }

    /// 쇼핑몰 제한을 넘지 않도록 10MB 아래로 저장한다.
    private func save(_ image: CGImage, to url: URL) throws {
        for quality in [0.92, 0.85, 0.75, 0.6, 0.45] {
            guard let data = image.jpeg(quality: quality) else { break }
            if data.count < 9_500_000 || quality == 0.45 { return try data.write(to: url) }
        }
        throw AppError("이미지를 저장하지 못했어요.")
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { loaded?.resume(); loaded = nil }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { loaded?.resume(throwing: error); loaded = nil }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        loaded?.resume(throwing: error); loaded = nil
    }
}
