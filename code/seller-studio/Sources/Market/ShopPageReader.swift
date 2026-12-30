import Foundation

/// 쇼핑몰 페이지의 HTML에서 상품 이름, 가격, 이미지 주소를 찾는다.
extension ShopPage {
    static func read(_ html: String, at url: URL) throws -> ShopPage {
        var page = ShopPage(url: url), found: [URL] = []
        func add(_ raw: String) {
            guard let link = link(raw, on: url), isPublic(link), !link.absoluteString.contains(#/(?i)(logo|icon|banner|btn_|button|sprite|blank|loading|noimg|no_image|share-image|\.svg|\.gif|_static)/#) else { return }
            // http 이미지는 맥이 막으므로 https로 받는다.
            let secure = link.scheme == "http" ? URL(string: "https" + link.absoluteString.dropFirst(4)) ?? link : link
            if !found.contains(secure) { found.append(secure) }
        }
        // 1. 검색 엔진에 알리려고 적어 둔 상품 정보. 가장 정확하다.
        let product = html.matches(of: #/(?is)<script[^>]+application/ld\+json[^>]*>(.*?)</script>/#).lazy
            .compactMap { try? JSONSerialization.jsonObject(with: Data(String($0.output.1).trimmed.utf8), options: .fragmentsAllowed) }.compactMap(Self.product).first
        if let product {
            page.name = plain(product["name"] as? String ?? "")
            Self.strings(product["image"]).forEach(add)
            let offers = Self.dictionaries(product["offers"])
            page.soldOut = !offers.isEmpty && offers.allSatisfy { ($0["availability"] as? String ?? "").contains(#/OutOfStock|SoldOut|Discontinued/#) }
            if let offer = offers.first, let value = Double("\(offer["price"] ?? offer["lowPrice"] ?? "")".replacingOccurrences(of: ",", with: "")), value > 0, (offer["priceCurrency"] as? String ?? "KRW") == "KRW" {
                page.price = "\(Int(value).formatted(.number.locale(Locale(identifier: "ko_KR"))))원"
            }
        }
        // 2. 링크를 붙여 넣을 때 보이는 대표 이미지와 제목.
        let kind = meta("og:type", html) ?? ""
        if page.name.isEmpty { page.name = plain(meta("og:title", html) ?? "") }
        if let image = meta("og:image", html) { add(image) }
        // 목록, 브랜드관, 첫 화면에는 상품 정보가 없다.
        guard product != nil || kind.contains("product") || looksLikeProduct(url), !page.name.isEmpty, let main = found.first else { throw Problem.notProduct }
        // 3. 같은 상품의 다른 이미지. 함께 보이는 추천 상품이 섞이지 않게, 상품 번호가 들어 있거나 대표 이미지와 같은 폴더에 있는 것만 고른다.
        // 상품 번호는 보통 주소 끝에 있는 긴 숫자다.
        let ids = url.absoluteString.matches(of: #/\d{5,}/#).map { String($0.output) }, folder = main.deletingLastPathComponent().absoluteString
        for match in html.matches(of: #/(?i)(?:https?:)?(?:\\?/\\?/)[^"'\s<>()]+?\.(?:jpe?g|png|webp)/#) {
            let raw = String(match.output)
            guard let link = link(raw, on: url) else { continue }
            let address = link.absoluteString
            if ids.contains(where: { address.contains($0) }) || (folder.count > 30 && folder.contains(#/\d{4,}/#) && !folder.contains(#//product/big//#) && address.hasPrefix(folder)) { add(raw) }
        }
        // 카페24로 만든 쇼핑몰은 상세 설명의 그림을 이렇게 적는다.
        for match in html.matches(of: #/(?i)ec-data-src=["']([^"']+)["']/#) { add(String(match.output.1)) }
        page.images = distinct(found)
        return page
    }

    /// 주소만 보고 상품 하나의 페이지인지 짐작한다.
    static func looksLikeProduct(_ url: URL) -> Bool {
        let address = url.absoluteString.lowercased()
        return address.contains(#/(product|goods|item|/pd/|prd|deal|shopping)/#) && address.contains(#/\d{3,}/#) && !address.contains(#/(category|categories|/list|search|/brand|/event|exhibition|/plan)/#)
    }

    /// 주소 뒤의 크기 값만 다른 같은 그림은 하나로 친다.
    private static func distinct(_ links: [URL]) -> [URL] {
        var seen: Set<String> = []
        return links.filter { seen.insert(($0.host() ?? "") + $0.path().replacing(#/_(\d{2,4})(x\d{2,4})?(?=\.\w+$)/#) { _ in "" }).inserted }
    }

    private static func meta(_ name: String, _ html: String) -> String? {
        for match in html.matches(of: #/(?is)<meta\s[^>]*>/#).prefix(200) {
            let tag = String(match.output)
            guard tag.contains("\"\(name)\"") || tag.contains("'\(name)'"), let value = tag.firstMatch(of: #/(?is)content\s*=\s*(?:"([^"]*)"|'([^']*)')/#) else { continue }
            let text = String(value.output.1 ?? value.output.2 ?? "").trimmed
            if !text.isEmpty { return text }
        }
        return nil
    }

    private static func plain(_ text: String) -> String {
        [("&amp;", "&"), ("&quot;", "\""), ("&#39;", "'"), ("&#x27;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " ")]
            .reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }.replacing(#/<[^>]+>|\s+/#) { _ in " " }.trimmed
    }

    /// 여러 겹으로 적힌 정보에서 상품을 찾는다.
    private static func product(_ value: Any) -> [String: Any]? {
        if let list = value as? [Any] { return list.lazy.compactMap(product).first }
        guard let item = value as? [String: Any] else { return nil }
        if strings(item["@type"]).contains(where: { ["Product", "ProductGroup"].contains($0) }) { return item }
        return ["@graph", "mainEntity"].lazy.compactMap { item[$0].flatMap(product) }.first
    }
    private static func strings(_ value: Any?) -> [String] {
        if let text = value as? String { return [text] }
        if let list = value as? [Any] { return list.flatMap(strings) }
        if let item = value as? [String: Any] { return strings(item["url"] ?? item["contentUrl"]) }
        return []
    }
    private static func dictionaries(_ value: Any?) -> [[String: Any]] {
        if let item = value as? [String: Any] { return item["offers"].map(dictionaries) ?? [item] }
        return (value as? [Any])?.flatMap(dictionaries) ?? []
    }
}
