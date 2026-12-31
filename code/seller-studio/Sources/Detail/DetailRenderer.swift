import AppKit
import WebKit

/// 상세페이지 HTML을 이미지로 저장한다.
@MainActor
final class DetailRenderer: NSObject, WKNavigationDelegate {
    nonisolated static let maxHeight = 65_000
    private var loaded: CheckedContinuation<Void, Error>?

    /// 폴더 안에 HTML, 전체 이미지, 구역별 이미지를 저장한다.
    func render(html: String, width: Int, to folder: URL) async throws {
        let page = Output.file("html", in: folder)
        try html.write(to: page, atomically: true, encoding: .utf8)
        let (data, heights) = try await pdf(of: page, width: width, in: folder), whole = try picture(data, width: width, height: heights.reduce(0, +))
        // JPG는 한 변이 65,535픽셀을 넘을 수 없다. 아주 긴 페이지는 이은 이미지만 줄이고, 나눈 이미지는 그대로 둔다.
        try Self.save(whole.height > Self.maxHeight ? whole.fitted(maxSide: CGFloat(Self.maxHeight)) ?? whole : whole, to: Output.file("jpg", in: folder))
        try slice(whole, heights: heights, to: folder.appendingPathComponent("나눠 올리기"))
    }

    /// 페이지를 열어 PDF로 바꾸고, 구역마다 높이를 잰다. 화면에 보이지 않는 긴 페이지도 빠짐없이 담긴다.
    private func pdf(of page: URL, width: Int, in folder: URL) async throws -> (data: Data, heights: [Int]) {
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

        let config = WKPDFConfiguration()
        config.rect = CGRect(x: 0, y: 0, width: width, height: total)
        return (try await web.pdf(configuration: config), heights)
    }

    private func picture(_ data: Data, width: Int, height total: Int) throws -> CGImage {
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

    private func slice(_ whole: CGImage, heights: [Int], to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var y = 0
        for (i, height) in heights.enumerated() {
            try Task.checkCancellation()
            if let part = whole.cropping(to: CGRect(x: 0, y: y, width: whole.width, height: height)) {
                try Self.save(part, to: folder.appendingPathComponent(String(format: "%02d.jpg", i + 1)))
            }
            y += height
        }
    }

    /// 쇼핑몰 제한을 넘지 않도록 10MB 아래로 저장한다.
    nonisolated static func save(_ image: CGImage, to url: URL) throws {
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
