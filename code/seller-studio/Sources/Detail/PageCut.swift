import CoreGraphics
import Foundation
import ImageIO

/// 만든 상세페이지에서 필요 없는 영역을 잘라 내고 위아래를 붙인다.
/// 구역별로 나눠 저장한 이미지를 잇대어 한 장처럼 다루고, 위치는 그 이미지의 픽셀로 센다.
struct PageCut {
    /// 구역 이미지 한 장에서 남긴 부분.
    struct Piece: Hashable, Sendable { let source: Int; var rows: Range<Int> }
    struct Source: Sendable { let file: URL, image: CGImage }

    static let slices = "나눠 올리기", backup = "편집 전"

    let folder: URL
    let sources: [Source]
    private(set) var pieces: [Piece]
    private var history: [[Piece]] = []

    init(folder: URL) throws {
        let dir = folder.appendingPathComponent(Self.slices)
        let files = ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "jpg" }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        self.folder = folder
        let sources = try files.map { file in
            guard let image = Self.read(file) else { throw AppError("'\(Self.slices)' 폴더의 \(file.lastPathComponent)을 열지 못했어요.") }
            return Source(file: file, image: image)
        }
        guard let width = sources.first?.image.width, sources.allSatisfy({ $0.image.width == width }) else { throw AppError("편집할 이미지를 '\(Self.slices)' 폴더에서 찾지 못했어요.") }
        self.sources = sources
        pieces = sources.indices.map { Piece(source: $0, rows: 0..<sources[$0].image.height) }
    }

    /// 저장하면서 파일이 바뀌어도 화면의 이미지가 남도록 미리 풀어 둔다.
    private static func read(_ file: URL) -> CGImage? {
        CGImageSourceCreateWithURL(file as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) }
    }

    var width: Int { sources[0].image.width }
    var height: Int { pieces.reduce(0) { $0 + $1.rows.count } }
    var isChanged: Bool { !history.isEmpty }
    /// 남긴 부분마다 페이지에서 시작하는 위치.
    var tops: [Int] { pieces.reduce(into: [0]) { $0.append($0.last! + $1.rows.count) }.dropLast() }
    /// 잘라 내고 붙인 자리.
    var seams: [Int] {
        zip(pieces.indices.dropFirst(), tops.dropFirst()).filter { i, _ in
            let above = pieces[i - 1], below = pieces[i]
            let joined = above.source == below.source ? above.rows.upperBound == below.rows.lowerBound
                : below.source == above.source + 1 && above.rows.upperBound == sources[above.source].image.height && below.rows.lowerBound == 0
            return !joined
        }.map(\.1)
    }
    /// 이 위치에 있는 구역. 가운데를 지운 구역은 남은 위아래를 함께 고른다.
    func section(at y: Int) -> Range<Int>? {
        guard let i = zip(pieces, tops).first(where: { $1 <= y && y < $1 + $0.rows.count })?.0.source else { return nil }
        let own = zip(pieces, tops).filter { $0.0.source == i }
        return own.first!.1..<(own.last!.1 + own.last!.0.rows.count)
    }

    /// 전부 지우면 페이지가 없어지므로 받지 않는다.
    func canRemove(_ band: Range<Int>) -> Bool { let band = band.clamped(to: 0..<height); return !band.isEmpty && band.count < height }

    mutating func remove(_ band: Range<Int>) {
        guard canRemove(band) else { return }
        history.append(pieces)
        pieces = zip(pieces, tops).flatMap { piece, top -> [Piece] in
            let cut = band.clamped(to: top..<(top + piece.rows.count)), from = piece.rows.lowerBound - top
            guard !cut.isEmpty else { return [piece] }
            return [piece.rows.lowerBound..<(cut.lowerBound + from), (cut.upperBound + from)..<piece.rows.upperBound].filter { !$0.isEmpty }.map { Piece(source: piece.source, rows: $0) }
        }
    }

    mutating func undo() { if let last = history.popLast() { pieces = last } }

    func image(_ piece: Piece) -> CGImage? {
        let image = sources[piece.source].image
        return piece.rows.count == image.height ? image : image.cropping(to: CGRect(x: 0, y: piece.rows.lowerBound, width: width, height: piece.rows.count))
    }
}

// MARK: - 저장

extension PageCut {
    static func hasBackup(_ folder: URL) -> Bool { FileManager.default.fileExists(atPath: folder.appendingPathComponent(backup).path) }

    private static func names(_ folder: URL) -> [String] { [Output.file("jpg", in: folder).lastPathComponent, Output.file("html", in: folder).lastPathComponent, slices] }

    /// 이은 이미지, 나눈 이미지, HTML을 남은 부분으로 바꾼다. 처음 것은 `편집 전` 폴더에 남긴다.
    func save() throws {
        do { try write() } catch let error as AppError { throw error } catch {
            throw AppError("편집한 상세페이지를 저장하지 못했어요. 결과 폴더에 저장할 수 있는지, 남은 용량이 있는지 확인해 주세요. 원래 파일은 그대로예요.")
        }
    }

    private func write() throws {
        let fm = FileManager.default, work = folder.appendingPathComponent(".편집-\(UUID().uuidString)")
        let parts = work.appendingPathComponent(Self.slices)
        try fm.createDirectory(at: parts, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: work) }
        var files: [URL] = []
        // 한 구역의 가운데를 지웠으면 남은 위아래를 한 장으로 붙인다.
        for group in Dictionary(grouping: pieces, by: \.source).sorted(by: { $0.key < $1.key }).map(\.value) {
            let file = parts.appendingPathComponent(String(format: "%02d.jpg", files.count + 1)), source = sources[group[0].source]
            if group.count == 1, group[0].rows.count == source.image.height {
                try fm.copyItem(at: source.file, to: file)
            } else { try DetailRenderer.save(try joined(group), to: file) }
            files.append(file)
        }
        let whole = try joined(pieces)
        try DetailRenderer.save(whole.height > DetailRenderer.maxHeight ? whole.fitted(maxSide: CGFloat(DetailRenderer.maxHeight)) ?? whole : whole, to: work.appendingPathComponent(Self.names(folder)[0]))
        try html(files).write(to: work.appendingPathComponent(Self.names(folder)[1]), atomically: true, encoding: .utf8)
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
