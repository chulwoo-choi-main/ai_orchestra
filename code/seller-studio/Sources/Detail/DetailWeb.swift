import AppKit
import WebKit

/// 상세페이지 HTML을 보이지 않는 창에 열고, 원하는 높이만큼 이미지로 바꾼다.
@MainActor
final class DetailWeb: NSObject, WKNavigationDelegate {
    let web: WKWebView, width: Int
    private var loaded: CheckedContinuation<Void, Error>?

    init(width: Int, config: WKWebViewConfiguration = .init()) {
        self.width = width
        web = WKWebView(frame: CGRect(x: 0, y: 0, width: width, height: 1200), configuration: config)
        super.init()
        web.navigationDelegate = self
    }

    func open(_ page: URL) async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            loaded = c
            web.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
        }
        try Task.checkCancellation()
    }

    /// `script`가 돌려준 JSON을 읽는다.
    func ask<T: Decodable>(_ script: String, _ arguments: [String: Any] = [:]) async throws -> T {
        guard let text = try await web.callAsyncJavaScript(script, arguments: arguments, contentWorld: .page) as? String else { throw AppError("상세페이지를 읽지 못했어요.") }
        return try JSONDecoder().decode(T.self, from: Data(text.utf8))
    }

    /// 페이지의 `rows`만 그린다. PDF로 바꿔 그리므로 화면에 보이지 않는 긴 페이지도 빠짐없이 담긴다. `total`은 페이지 전체 높이다.
    func picture(_ rows: Range<Int>, total: Int) async throws -> CGImage {
        web.frame.size.height = CGFloat(total)
        let config = WKPDFConfiguration()
        config.rect = CGRect(x: 0, y: rows.lowerBound, width: width, height: rows.count)
        return try draw(try await web.pdf(configuration: config), height: rows.count)
    }

    private func draw(_ data: Data, height total: Int) throws -> CGImage {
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
        return whole
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { loaded?.resume(); loaded = nil }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { loaded?.resume(throwing: error); loaded = nil }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        loaded?.resume(throwing: error); loaded = nil
    }
}
