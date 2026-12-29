import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// 쇼핑몰의 상품 페이지 하나를 열어 이름, 가격, 이미지를 읽는다. 자동 접속을 막은 쇼핑몰은 우회하지 않는다.
struct ShopPage: Sendable {
    let url: URL
    var name = "", price = "", images: [URL] = [], soldOut = false

    enum Problem: Error { case blocked(URL), notProduct }

    // MARK: 열기

    /// 앱 이름을 그대로 밝힌다. 브라우저인 척하지 않는다. 로그인 정보나 쿠키도 남기지 않는다.
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 40
        config.httpAdditionalHeaders = ["User-Agent": "SellerStudio/1.0", "Accept-Language": "ko"]
        return URLSession(configuration: config)
    }()

    /// 자동으로 넘어가지 않고 다음 주소만 알아본다.
    private final class Stop: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? { nil }
    }

    /// 이미지는 옮겨 간 주소도 열어도 되는 곳일 때만 따라간다.
    private final class Guarded: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? {
            request.url.map { ShopPage.isPublic($0) && !ShopPage.isLinkOnly($0) } == true ? request : nil
        }
    }

    /// 웹 주소만 연다. AI가 준 주소이므로 이 맥이나 집 안의 기기를 가리키는 것은 열지 않는다.
    static func isPublic(_ url: URL) -> Bool {
        guard ["https", "http"].contains(url.scheme?.lowercased()), let host = url.host()?.lowercased(), host.contains(".") else { return false }
        return !host.hasSuffix(".local") && !host.hasSuffix(".localhost") && !host.contains(":") && !host.contains(#/^[0-9.]+$/#)
    }
    static func isLinkOnly(_ url: URL) -> Bool {
        let host = url.host()?.lowercased() ?? ""
        return Settings.linkOnlyShops.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    /// 페이지를 열어 읽는다. 옮겨 간 주소마다 그 쇼핑몰이 자동 접속을 허락하는지 먼저 확인한다.
    static func open(_ start: URL) async throws -> ShopPage {
        var url = start
        for _ in 0..<6 {
            guard isPublic(url) else { throw Problem.notProduct }
            // 구글 검색이 주는 전달용 주소는 쇼핑몰이 아니다. 다음 주소만 알아낸다.
            if url.host() != "vertexaisearch.cloud.google.com" {
                if isLinkOnly(url) { throw Problem.blocked(url) }
                guard await Robots.shared.allows(url) else { throw Problem.blocked(url) }
            }
            var request = URLRequest(url: url)
            request.setValue("text/html", forHTTPHeaderField: "Accept")
            let reply: (Data, URLResponse)
            do { reply = try await session.data(for: request, delegate: Stop()) } catch {
                try Task.checkCancellation()
                throw Problem.blocked(url)
            }
            guard let http = reply.1 as? HTTPURLResponse else { throw Problem.notProduct }
            if (300..<400).contains(http.statusCode), let place = http.value(forHTTPHeaderField: "Location"), let next = link(place, on: url) { url = next; continue }
            if [401, 403, 406, 429, 503].contains(http.statusCode) { throw Problem.blocked(url) }
            guard http.statusCode == 200, reply.0.count < 12_000_000 else { throw Problem.notProduct }
            return try read(text(reply.0, http), at: url)
        }
        throw Problem.notProduct
    }

    /// 한글 주소나 "//"로 시작하는 주소도 읽는다.
    private static func link(_ raw: String, on page: URL) -> URL? {
        let clean = raw.replacingOccurrences(of: "\\/", with: "/").replacingOccurrences(of: "\\u002F", with: "/", options: .caseInsensitive).replacingOccurrences(of: "&amp;", with: "&").trimmed
        return URL(string: clean, relativeTo: page)?.absoluteURL
    }

    /// 오래된 쇼핑몰은 UTF-8이 아닌 한글(EUC-KR)을 쓴다.
    private static func text(_ data: Data, _ http: HTTPURLResponse) -> String {
        let head = String(decoding: data.prefix(3000), as: UTF8.self)
        let name = http.textEncodingName ?? head.firstMatch(of: #/(?i)charset=["']?([\w-]+)/#).map { String($0.output.1) } ?? "utf-8"
        let code = CFStringConvertIANACharSetNameToEncoding(name as CFString)
        if code != kCFStringEncodingInvalidId, let text = String(data: data, encoding: .init(rawValue: CFStringConvertEncodingToNSStringEncoding(code))) { return text }
        return String(decoding: data, as: UTF8.self)
    }

    // MARK: 읽기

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

    // MARK: 이미지

    /// 작은 그림과 똑같은 그림을 빼고 받는다. 받지 못한 것은 건너뛴다.
    static func pictures(_ links: [URL], limit: Int, least: Int = 400) async -> [ShopImage] {
        var made: [Int: ShopImage] = [:]
        await withTaskGroup(of: (Int, ShopImage?).self) { group in
            var next = 0
            func more() { if next < min(links.count, limit * 3) { let i = next; next += 1; group.addTask { (i, await picture(links[i], least: least)) } } }
            for _ in 0..<6 { more() }
            for await (i, image) in group { made[i] = image; if made.count < limit { more() } }
        }
        // 크기만 다른 같은 사진은 큰 것만 남긴다.
        var kept: [(image: ShopImage, tone: [Int])] = []
        for image in made.sorted(by: { $0.key < $1.key }).map(\.value) {
            let tone = tones(image.preview)
            if let same = kept.firstIndex(where: { near($0.tone, tone) }) {
                if image.width > kept[same].image.width { kept[same] = (image, tone) }
            } else { kept.append((image, tone)) }
        }
        return Array(kept.map(\.image).prefix(limit))
    }

    /// 16x16으로 줄인 색. 색만 다른 상품은 다른 사진으로 본다.
    private static func tones(_ image: CGImage) -> [Int] {
        guard let context = makeContext(16, 16) else { return [] }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: 16, height: 16))
        guard let data = context.data else { return [] }
        let px = data.assumingMemoryBound(to: UInt8.self), row = context.bytesPerRow
        return (0..<16).flatMap { y in (0..<16).flatMap { x in (0..<3).map { Int(px[y * row + x * 4 + $0]) } } }
    }
    private static func near(_ a: [Int], _ b: [Int]) -> Bool {
        !a.isEmpty && a.count == b.count && zip(a, b).reduce(0) { $0 + abs($1.0 - $1.1) } < a.count * 4
    }

    static func picture(_ url: URL, least: Int) async -> ShopImage? {
        guard isPublic(url), !isLinkOnly(url), let (data, response) = try? await session.data(from: url, delegate: Guarded()), (response as? HTTPURLResponse)?.statusCode == 200, data.count < 25_000_000,
              let source = CGImageSourceCreateWithData(data as CFData, nil), let type = CGImageSourceGetType(source).flatMap({ UTType($0 as String) }),
              let size = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any], let w = size[kCGImagePropertyPixelWidth] as? Int, let h = size[kCGImagePropertyPixelHeight] as? Int,
              min(w, h) >= least,
              // 세로로 긴 그림은 글이 섞인 상세 설명이다.
              max(w, h) <= min(w, h) * 2,
              let small = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 480] as CFDictionary) else { return nil }
        return ShopImage(data: data, type: type, width: w, height: h, preview: small, digest: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined())
    }
}

/// 상품 페이지에서 받은 이미지 하나. 원본 파일을 그대로 들고 있다.
struct ShopImage: Identifiable, @unchecked Sendable {
    let id = UUID()
    let data: Data, type: UTType, width: Int, height: Int, preview: CGImage, digest: String

    /// 내려받을 파일. 쇼핑몰에 다시 올릴 수 있게 WebP 같은 형식은 JPG로 바꾼다.
    var file: (data: Data, ext: String)? {
        if type == .jpeg { return (data, "jpg") }
        if type == .png { return (data, "png") }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return image.jpeg(quality: 0.95).map { ($0, "jpg") }
    }
}

/// 쇼핑몰의 robots.txt. 모든 프로그램(`*`)에 막은 곳은 열지 않는다.
actor Robots {
    static let shared = Robots()
    private var rules: [String: [(allow: Bool, path: String)]] = [:]

    func allows(_ url: URL) async -> Bool {
        guard let host = url.host(), let scheme = url.scheme else { return false }
        if rules[host] == nil {
            var request = URLRequest(url: URL(string: "\(scheme)://\(host)/robots.txt")!, timeoutInterval: 8)
            request.setValue("SellerStudio/1.0", forHTTPHeaderField: "User-Agent")
            let reply = try? await URLSession.shared.data(for: request)
            // 파일이 없으면(4xx) 막지 않은 것이다. 답이 없거나 서버 오류면 알 수 없으므로 열지 않고, 다음에 다시 확인한다.
            guard let reply, let status = (reply.1 as? HTTPURLResponse)?.statusCode, status == 200 || (400..<500).contains(status) else { return false }
            rules[host] = status == 200 ? Self.read(String(decoding: reply.0.prefix(500_000), as: UTF8.self)) : []
        }
        let path = url.path(percentEncoded: true) + (url.query().map { "?\($0)" } ?? "")
        return Self.allows(path.isEmpty ? "/" : path, rules[host] ?? [])
    }

    static func read(_ text: String) -> [(allow: Bool, path: String)] {
        var rules: [(Bool, String)] = [], ours = false, naming = false
        for line in text.components(separatedBy: .newlines) {
            let parts = line.prefix { $0 != "#" }.split(separator: ":", maxSplits: 1).map { String($0).trimmed }
            guard let key = parts.first?.lowercased(), !key.isEmpty else { continue }
            let value = parts.count > 1 ? parts[1] : ""
            if key == "user-agent" {
                if !naming { ours = false }
                naming = true
                if value == "*" || value.lowercased() == "sellerstudio" { ours = true }
            } else {
                naming = false
                if ours, key == "allow" || key == "disallow", !value.isEmpty { rules.append((key == "allow", value)) }
            }
        }
        return rules
    }

    /// 가장 길게 맞는 규칙을 따른다. 길이가 같으면 허락하는 쪽을 따른다.
    static func allows(_ path: String, _ rules: [(allow: Bool, path: String)]) -> Bool {
        let hits = rules.filter { rule in
            var pattern = NSRegularExpression.escapedPattern(for: rule.path).replacingOccurrences(of: "\\*", with: ".*")
            if pattern.hasSuffix("\\$") { pattern = String(pattern.dropLast(2)) + "$" }
            return path.range(of: "^" + pattern, options: .regularExpression) != nil
        }
        return hits.max { ($0.path.count, $0.allow ? 1 : 0) < ($1.path.count, $1.allow ? 1 : 0) }?.allow ?? true
    }
}
