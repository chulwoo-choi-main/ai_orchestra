import CoreGraphics
import Foundation

/// 화면과 명령줄이 함께 쓰는 제작 과정. 실패하거나 취소하면 만들던 폴더를 지운다.
enum Maker {
    /// 올릴 글 끝에 붙이는 AI 안내. 영상 안에는 표시하지 않으므로, 음성과 동영상 모델의 라이선스가 정한 표시는 이 글이 맡는다.
    static func notice(_ copy: ShortsCopy, images: [String: Asset], voice: Bool, moved: Bool) -> String {
        let staged = images.values.contains(where: \.isAI)
        let voiced = voice && copy.scenes.contains { !$0.narration.trimmed.isEmpty }
        let made = [moved ? "영상" : nil, staged ? "이미지" : nil, voiced ? "음성" : nil].compactMap { $0 }
        let lines = [made.isEmpty ? nil : "※ AI로 만든 \(made.joined(separator: ", "))\(made.last == "이미지" ? "가" : "이") 들어 있어요.",
                     PhotoCleaner.isUsed(copy.checkItems) ? "※ 상품 사진 일부는 이물질이나 포장 비닐을 AI로 지워 보정했어요." : nil].compactMap { $0 }
        return lines.isEmpty ? "" : "\n\n" + lines.joined(separator: "\n")
    }

    static func shorts(copy: ShortsCopy, info: ProductInfo, images: [String: Asset], market: MarketReport?, voice: Voice?, music: Bool, motion: Bool, root: URL = Output.root,
                       step: @escaping @Sendable (String) -> Void, progress: @escaping @Sendable (Double) -> Void) async throws -> (folder: URL, notice: String, notes: [String], parts: EditParts) {
        let folder = try Output.newFolder(name: copy.productName, kind: "숏폼", root: root)
        do {
            let assets = copy.shots.compactMap { images[$0.key] }
            // 다 만든 뒤에 옮긴다. 저장 폴더에 만들다 만 파일이 남지 않는다.
            let work = FileManager.default.temporaryDirectory.appendingPathComponent("seller-video-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: work) }
            let video = work.appendingPathComponent("video.mp4")
            let made = try await ShortsRenderer.render(copy: copy, images: images, voice: voice, music: music, motion: motion && Motion.isInstalled, to: video, step: step, progress: progress)
            try FileManager.default.moveItem(at: video, to: Output.file("mp4", in: folder))
            let notice = notice(copy, images: images, voice: voice != nil, moved: made.moved)
            let text = "[유튜브 쇼츠]\n\(copy.youtubeText)\(notice)\n\n\n[인스타그램 릴스]\n\(copy.instagramText)\(notice)\n" + (notice.isEmpty ? "" : "\n\n[안내]\n올릴 때 AI 콘텐츠 표시 항목이 있으면 확인해 주세요. 위의 AI 안내 문구는 지우지 마세요.\n")
            try text.write(to: folder.appendingPathComponent("업로드 문구.txt"), atomically: true, encoding: .utf8)
            if let strategy = copy.strategy, !strategy.isEmpty {
                try "숏폼 구성\n\n\(strategy.joined(separator: "\n"))\n".write(to: folder.appendingPathComponent("숏폼 구성.txt"), atomically: true, encoding: .utf8)
            }
            try saveMaterials(assets, market, in: folder)
            return (folder, notice, made.notes, made.parts)
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    @MainActor
    static func detail(copy: DetailCopy, info: ProductInfo, images: [String: Asset], market: MarketReport?, width: Int, root: URL = Output.root) async throws -> URL {
        let folder = try Output.newFolder(name: copy.productName, kind: Output.detail, root: root)
        do {
            try await WorkLog.step("상세페이지 만들기") { try await DetailRenderer().render(html: DetailPage.html(copy: copy, info: info.told(market), images: images, width: width), width: width, to: folder) }
            try saveMaterials(copy.shots.compactMap { images[$0.key] }, market, in: folder)
            try market?.study?.fileText.write(to: folder.appendingPathComponent("상품 자료.txt"), atomically: true, encoding: .utf8)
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
