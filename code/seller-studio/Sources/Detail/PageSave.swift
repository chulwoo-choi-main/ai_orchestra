import CoreGraphics
import Foundation

/// 편집한 상세페이지를 저장하고 처음 모습으로 되돌린다.
extension PageCut {
    static func hasBackup(_ folder: URL) -> Bool { FileManager.default.fileExists(atPath: folder.appendingPathComponent(backup).path) }

    private static func names(_ folder: URL) -> [String] { [Output.file("jpg", in: folder).lastPathComponent, Output.file("html", in: folder).lastPathComponent, slices, PageRecord.name] }

    /// 이은 이미지, 나눈 이미지, HTML을 편집한 모습으로 바꾼다. 처음 것은 `편집 전` 폴더에 남긴다.
    /// `text`는 고친 글자가 들어간 HTML이고, 잘라 낸 곳이 없을 때만 쓴다.
    func save(text: String? = nil) throws {
        guard stale.isEmpty else { throw AppError("고친 글자를 아직 그리는 중이에요. 잠시 뒤에 다시 눌러 주세요.") }
        do { try write(text) } catch let error as AppError { throw error } catch {
            throw AppError("편집한 상세페이지를 저장하지 못했어요. 결과 폴더에 저장할 수 있는지, 남은 용량이 있는지 확인해 주세요. 원래 파일은 그대로예요.")
        }
    }

    private func write(_ text: String?) throws {
        let fm = FileManager.default, work = folder.appendingPathComponent(".편집-\(UUID().uuidString)")
        let parts = work.appendingPathComponent(Self.slices)
        try fm.createDirectory(at: parts, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: work) }
        var files: [URL] = []
        // 한 구역의 가운데를 지웠으면 남은 위아래를 한 장으로 붙인다.
        for group in Dictionary(grouping: pieces, by: \.source).sorted(by: { $0.key < $1.key }).map(\.value) {
            let file = parts.appendingPathComponent(String(format: "%02d.jpg", files.count + 1)), source = sources[group[0].source]
            if let old = source.file, group.count == 1, group[0].rows.count == source.image.height {
                try fm.copyItem(at: old, to: file)
            } else { try DetailRenderer.save(try joined(group), to: file) }
            files.append(file)
        }
        let whole = try joined(pieces)
        try DetailRenderer.save(whole.height > DetailRenderer.maxHeight ? whole.fitted(maxSide: CGFloat(DetailRenderer.maxHeight)) ?? whole : whole, to: work.appendingPathComponent(Self.names(folder)[0]))
        try (isWhole ? text ?? html(files) : html(files)).write(to: work.appendingPathComponent(Self.names(folder)[1]), atomically: true, encoding: .utf8)
        // 원래 HTML이 없는 페이지는 다시 열 때 지금 이미지에서 시작한다.
        if page != nil { try PageRecord.write(self, in: work) }
        try Self.swap(in: folder, with: work, keep: !Self.hasBackup(folder))
    }

    /// `편집 전`에 남겨 둔 처음 페이지로 돌아간다.
    static func restore(_ folder: URL) throws {
        try swap(in: folder, with: folder.appendingPathComponent(backup), keep: false)
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(backup))
    }

    /// 지금 파일을 빼고 새 파일을 넣는다. 도중에 실패하면 모두 제자리로 돌린다.
    private static func swap(in folder: URL, with new: URL, keep: Bool) throws {
        let fm = FileManager.default, old = folder.appendingPathComponent(keep ? backup : ".전-\(UUID().uuidString)")
        var moved: [(from: URL, to: URL)] = []
        func move(_ from: URL, _ to: URL) throws { try fm.moveItem(at: from, to: to); moved.append((from, to)) }
        try fm.createDirectory(at: old, withIntermediateDirectories: false)
        do {
            for name in names(folder) where fm.fileExists(atPath: folder.appendingPathComponent(name).path) { try move(folder.appendingPathComponent(name), old.appendingPathComponent(name)) }
            for name in names(folder) where fm.fileExists(atPath: new.appendingPathComponent(name).path) { try move(new.appendingPathComponent(name), folder.appendingPathComponent(name)) }
        } catch {
            for step in moved.reversed() { try? fm.moveItem(at: step.to, to: step.from) }
            // 되돌리지 못한 파일이 남아 있으면 지우지 않는다.
            if (try? fm.contentsOfDirectory(atPath: old.path))?.isEmpty == true { try? fm.removeItem(at: old) }
            throw AppError("편집한 상세페이지를 저장하지 못했어요. (\(error.localizedDescription))")
        }
        if !keep { try? fm.removeItem(at: old) }
    }

    private func joined(_ pieces: [Piece]) throws -> CGImage {
        let total = pieces.reduce(0) { $0 + $1.rows.count }
        guard let ctx = makeContext(width, total) else { throw AppError("상세페이지가 너무 길어 이미지로 만들지 못했어요.") }
        ctx.interpolationQuality = .none
        var top = total
        for piece in pieces {
            top -= piece.rows.count
            if let part = image(piece) { ctx.draw(part, in: CGRect(x: 0, y: top, width: width, height: piece.rows.count)) }
        }
        guard let made = ctx.makeImage() else { throw AppError("상세페이지를 이미지로 바꾸지 못했어요.") }
        return made
    }

    /// 구역 가운데를 자르면 원래 HTML과 어긋나므로, 나눈 이미지를 차례로 놓은 HTML로 바꾼다.
    private func html(_ files: [URL]) throws -> String {
        let images = try files.map { "<img src=\"data:image/jpeg;base64,\(try Data(contentsOf: $0).base64EncodedString())\" alt=\"\">" }
        return """
        <!DOCTYPE html>
        <html lang="ko"><head><meta charset="utf-8"><title>상세페이지</title>
        <style>body{margin:0}main{width:\(width)px;max-width:100%;margin:0 auto}img{display:block;width:100%}</style></head>
        <body><main>
        \(images.joined(separator: "\n"))
        </main></body></html>
        """
    }
}
