import AppKit

/// 상세페이지 HTML을 이미지로 저장한다.
@MainActor
final class DetailRenderer {
    nonisolated static let maxHeight = 65_000

    /// 폴더 안에 HTML, 전체 이미지, 구역별 이미지를 저장한다.
    func render(html: String, width: Int, to folder: URL) async throws {
        let page = Output.file("html", in: folder)
        try html.write(to: page, atomically: true, encoding: .utf8)
        let (whole, heights) = try await picture(of: page, width: width)
        // JPG는 한 변이 65,535픽셀을 넘을 수 없다. 아주 긴 페이지는 이은 이미지만 줄이고, 나눈 이미지는 그대로 둔다.
        try Self.save(whole.height > Self.maxHeight ? whole.fitted(maxSide: CGFloat(Self.maxHeight)) ?? whole : whole, to: Output.file("jpg", in: folder))
        try slice(whole, heights: heights, to: folder.appendingPathComponent("나눠 올리기"))
    }

    /// 페이지를 그리고, 구역마다 높이를 잰다.
    private func picture(of page: URL, width: Int) async throws -> (whole: CGImage, heights: [Int]) {
        let sheet = DetailWeb(width: width)
        try await sheet.open(page)
        // 구역 경계가 소수점이면 이미지 사이에 선이 보이므로 높이를 정수로 맞춘다.
        let heights: [Int] = try await sheet.ask("""
        return JSON.stringify([...document.querySelectorAll('section')].map(s => { const h = Math.ceil(s.getBoundingClientRect().height); s.style.height = h + 'px'; return h; }))
        """)
        guard !heights.isEmpty else { throw AppError("상세페이지 크기를 재지 못했어요.") }
        let total = heights.reduce(0, +)
        return (try await sheet.picture(0..<total, total: total), heights)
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
}
