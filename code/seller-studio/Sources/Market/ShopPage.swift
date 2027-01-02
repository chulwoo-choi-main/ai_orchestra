import Foundation

/// 쇼핑몰의 상품 페이지 하나를 열어 이름, 가격, 이미지를 읽는다. 자동 접속을 막은 쇼핑몰은 우회하지 않는다.
struct ShopPage: Sendable {
    let url: URL
    var name = "", price = "", images: [URL] = [], soldOut = false

    enum Problem: Error { case blocked(URL), notProduct }

    // MARK: 열기

    /// 앱 이름을 그대로 밝힌다. 브라우저인 척하지 않는다. 로그인 정보나 쿠키도 남기지 않는다.
    static let session: URLSession = {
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

    /// 웹 주소만 연다. AI가 준 주소이므로 이 맥이나 집 안의 기기를 가리키는 것은 열지 않는다.
    static func isPublic(_ url: URL) -> Bool {
        guard ["https", "http"].contains(url.scheme?.lowercased()), let host = url.host()?.lowercased(), host.contains(".") else { return false }
        return !host.hasSuffix(".local") && !host.hasSuffix(".localhost") && !host.contains(":") && !host.contains(#/^[0-9.]+$/#)
    }
    /// http 주소는 맥이 막으므로 https로 연다.
    static func secure(_ url: URL) -> URL {
        url.scheme?.lowercased() == "http" ? URL(string: "https" + url.absoluteString.dropFirst(4)) ?? url : url
    }
    static func isLinkOnly(_ url: URL) -> Bool {
        let host = url.host()?.lowercased() ?? ""
        return Settings.linkOnlyShops.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    /// 페이지를 열어 읽는다. 옮겨 간 주소마다 그 쇼핑몰이 자동 접속을 허락하는지 먼저 확인한다.
    static func open(_ start: URL) async throws -> ShopPage {
        let page = try await load(start)
        return try read(page.html, at: page.url)
    }

    /// 페이지의 HTML과, 옮겨 간 마지막 주소.
    static func load(_ start: URL) async throws -> (html: String, url: URL) {
        var url = start
        for _ in 0..<6 {
            url = secure(url)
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
            return (text(reply.0, http), url)
        }
        throw Problem.notProduct
    }

    /// HTML에서 화면에 보이는 글과, 그림을 설명하는 글만 남긴다.
    static func words(_ html: String) -> String {
        let notes = html.matches(of: #/(?i)(?:alt|content)="([^"]{4,400})"/#).map { String($0.output.1) }.joined(separator: " ")
        let text = html.replacing(#/(?is)<(script|style|noscript)[^>]*>.*?</\1>/#, with: " ").replacing(#/<[^>]+>/#, with: " ")
        return (text + " " + notes).replacingOccurrences(of: "&nbsp;", with: " ").replacingOccurrences(of: "&amp;", with: "&").replacing(#/\s+/#, with: " ")
    }

    /// 한글 주소나 "//"로 시작하는 주소도 읽는다.
    static func link(_ raw: String, on page: URL) -> URL? {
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
}
