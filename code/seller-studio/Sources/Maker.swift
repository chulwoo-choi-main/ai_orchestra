import CoreGraphics
import Foundation

/// 화면과 명령줄이 함께 쓰는 제작 과정. 실패하거나 취소하면 만들던 폴더를 지운다.
enum Maker {
    static func shorts(copy: ShortsCopy, info: ProductInfo, images: [String: Asset], market: MarketReport?, voice: Bool, music: Bool, root: URL = Output.root,
                       progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let folder = try Output.newFolder(name: copy.productName, kind: "숏폼", root: root)
        do {
            let assets = copy.shots.compactMap { images[$0.key] }
            // 다 만든 뒤에 옮긴다. 저장 폴더에 만들다 만 파일이 남지 않는다.
            let work = FileManager.default.temporaryDirectory.appendingPathComponent("seller-video-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: work) }
            let video = work.appendingPathComponent("video.mp4")
            try await ShortsRenderer.render(copy: copy, info: info, images: images, voice: voice, music: music, to: video, progress: progress)
            try FileManager.default.moveItem(at: video, to: Output.file("mp4", in: folder))
            let text = "[유튜브 쇼츠]\n\(copy.youtubeText)\n\n\n[인스타그램 릴스]\n\(copy.instagramText)\n" + (assets.contains(where: \.staged) ? "\n\n[안내]\nAI로 연출한 이미지가 들어 있어요. 올릴 때 AI 콘텐츠 표시 항목이 있으면 확인해 주세요.\n" : "")
            try text.write(to: folder.appendingPathComponent("업로드 문구.txt"), atomically: true, encoding: .utf8)
            try saveMaterials(assets, market, in: folder)
            return folder
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    @MainActor
    static func detail(copy: DetailCopy, info: ProductInfo, images: [String: Asset], market: MarketReport?, width: Int, root: URL = Output.root) async throws -> URL {
        let folder = try Output.newFolder(name: copy.productName, kind: "상세페이지", root: root)
        do {
            try await DetailRenderer().render(html: DetailPage.html(copy: copy, info: info, images: images, width: width), width: width, to: folder)
            try saveMaterials(copy.shots.compactMap { images[$0.key] }, market, in: folder)
            return folder
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    /// 비교 내용과 연출 이미지 원본을 함께 저장한다.
    private static func saveMaterials(_ assets: [Asset], _ market: MarketReport?, in folder: URL) throws {
        try market?.fileText.write(to: folder.appendingPathComponent("비슷한 상품 비교.txt"), atomically: true, encoding: .utf8)
        let staged = assets.filter(\.staged)
        guard !staged.isEmpty else { return }
        let dir = folder.appendingPathComponent("연출 이미지")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for (i, asset) in staged.enumerated() {
            try asset.image.jpeg(quality: 0.92)?.write(to: dir.appendingPathComponent(String(format: "%02d.jpg", i + 1)))
        }
    }
}
