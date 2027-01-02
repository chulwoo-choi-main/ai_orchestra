import AppKit
import WebKit

/// 상품 페이지를 보이지 않는 창에 열어 위에서부터 그림으로 담는다. 로그인 정보와 쿠키는 쓰지도 남기지도 않는다.
@MainActor
enum PageShot {
    private static let width = 860, tall = 1700, most = 5
    /// 한 페이지에 쓰는 가장 긴 시간(초).
    private static let patience = 14.0

    /// `url`은 이미 자동 접속을 허락하는지 확인한 주소다. 담지 못하면 빈 목록이다.
    static func take(_ url: URL) async -> [CGImage] {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.applicationNameForUserAgent = "SellerStudio/1.0"
        config.mediaTypesRequiringUserActionForPlayback = .all
        let sheet = DetailWeb(width: width, config: config), web = sheet.web, start = Date()
        defer { web.stopLoading() }
        web.load(URLRequest(url: url, timeoutInterval: patience))
        func wait(_ seconds: Double, until done: () -> Bool = { false }) async {
            let end = min(Date().addingTimeInterval(seconds), start.addingTimeInterval(patience))
            while Date() < end, !done(), !Task.isCancelled { try? await Task.sleep(for: .milliseconds(200)) }
        }
        await wait(9) { web.estimatedProgress >= 1 }
        // 화면에 보일 때 불러오는 그림이 많다. 아래까지 훑어 모두 불러오게 한다.
        let script = """
        document.querySelectorAll('img').forEach(i => { i.loading = 'eager'; for (const k of ['ec-data-src', 'data-src', 'data-original', 'data-lazy']) { const v = i.getAttribute(k); if (v) { i.src = v; break; } } });
        document.querySelectorAll('*').forEach(e => { if (['fixed', 'sticky'].includes(getComputedStyle(e).position)) e.style.setProperty('display', 'none', 'important'); });
        for (let y = 0; y < Math.min(document.body.scrollHeight, 20000); y += 1000) { window.scrollTo(0, y); await new Promise(r => setTimeout(r, 40)); }
        window.scrollTo(0, 0);
        return JSON.stringify(Math.max(document.body.scrollHeight, document.documentElement.scrollHeight));
        """
        guard let _: Int = try? await sheet.ask(script) else { CommandLog.note("[상품 조사] 화면을 읽지 못함: \(url.host() ?? "")"); return [] }
        await wait(3)
        // 상품 설명이 시작되는 곳. 큰 그림이 처음 나오는 자리부터 담는다.
        struct Place: Decodable { var top: Int, height: Int }
        guard let place: Place = try? await sheet.ask("""
        const big = [...document.images].map(i => i.getBoundingClientRect()).filter(r => r.width > 500 && r.height > 500).map(r => r.top + scrollY).sort((a, b) => a - b);
        const height = Math.max(document.body.scrollHeight, document.documentElement.scrollHeight);
        return JSON.stringify({top: Math.round(Math.max(0, Math.min(big.length > 1 ? big[1] - 40 : 0, height - 1000))), height: height});
        """), place.height > 400 else { return [] }
        let total = min(place.height, place.top + tall * most)
        guard let whole = try? await sheet.picture(place.top..<total, total: total) else { CommandLog.note("[상품 조사] 화면을 담지 못함: \(url.host() ?? "")"); return [] }
        let images = stride(from: 0, to: whole.height, by: tall).compactMap { y in whole.cropping(to: CGRect(x: 0, y: y, width: width, height: min(tall, whole.height - y))) }
            .filter { $0.height > 200 && !$0.isBlank }
        CommandLog.note("[상품 조사] 화면 \(images.count)장: \(url.host() ?? "")")
        return images
    }
}

private extension CGImage {
    /// 한 가지 색만 있는 빈 화면인지.
    var isBlank: Bool {
        guard let ctx = makeContext(24, 48) else { return true }
        ctx.draw(self, in: CGRect(x: 0, y: 0, width: 24, height: 48))
        guard let px = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return true }
        let values = (0..<48).flatMap { y in (0..<24).map { Int(px[y * ctx.bytesPerRow + $0 * 4 + 1]) } }
        return (values.max() ?? 0) - (values.min() ?? 0) < 12
    }
}
