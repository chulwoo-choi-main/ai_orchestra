import CoreGraphics
import Foundation
import ImageIO

/// 만든 상세페이지에서 필요 없는 영역을 잘라 내고 위아래를 붙이고, 글자를 고친다.
/// 구역별로 나눠 저장한 이미지를 잇대어 한 장처럼 다루고, 위치는 그 이미지의 픽셀로 센다.
struct PageCut {
    /// 구역 이미지 한 장에서 남긴 부분.
    struct Piece: Codable, Hashable, Sendable { let source: Int; var rows: Range<Int> }
    /// 구역 이미지. `file`은 이 이미지가 저장된 파일이고, 글자를 고쳐 새로 그렸으면 nil이다. `edits`는 이 이미지에 들어간 고친 글자다.
    struct Source: Sendable {
        let file: URL?, image: CGImage
        var edits: [Int: TextEdit] = [:]
        var layout: TextLayout?
    }
    private struct State { var sources: [Source], pieces: [Piece], texts: [Int: TextEdit] }

    static let slices = "나눠 올리기", backup = "편집 전"

    let folder: URL
    /// 글자를 고칠 때 여는 원래 HTML. 글자를 고칠 수 없는 페이지면 nil이다.
    let page: URL?
    private var now: State
    private var history: [State] = []
    /// 한 글자의 같은 속성을 이어서 고치는 동안에는 되돌릴 자리를 하나만 남긴다.
    private var last = ""

    var sources: [Source] { now.sources }
    var pieces: [Piece] { now.pieces }
    /// 고친 글자. 아직 그리지 않은 것도 있다.
    var texts: [Int: TextEdit] { now.texts }

    init(folder: URL) throws {
        self.folder = folder
        let first = folder.appendingPathComponent(Self.backup), record = PageRecord(folder: folder), html = Output.file("html", in: folder).lastPathComponent
        // 편집 기록이 있으면 처음 페이지에서 시작해 그대로 되살린다. 그래야 잘라 낸 페이지도 글자를 고칠 수 있다.
        if Self.hasBackup(folder), let record, var old = try? Self.load(first), record.fits(old) {
            for (i, file) in record.redrawn {
                guard let image = Self.read(file) else { throw AppError("편집하던 구역 이미지를 열지 못했어요.") }
                old[i] = Source(file: file, image: image, edits: record.texts.filter { PageText.section($0.key) == i })
            }
            if record.pieces.allSatisfy({ $0.rows.upperBound <= old[$0.source].image.height }) {
                now = State(sources: old, pieces: record.pieces, texts: record.texts)
                page = first.appendingPathComponent(html)
                return
            }
        }
        let sources = try Self.load(folder)
        now = State(sources: sources, pieces: sources.indices.map { Piece(source: $0, rows: 0..<sources[$0].image.height) }, texts: [:])
        // 기록 없이 잘라 낸 예전 페이지의 HTML에는 글자 대신 이미지만 있다.
        page = Self.hasBackup(folder) ? nil : folder.appendingPathComponent(html)
    }

    private static func load(_ folder: URL) throws -> [Source] {
        let dir = folder.appendingPathComponent(slices)
        let files = ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "jpg" }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        let sources = try files.map { file in
            guard let image = read(file) else { throw AppError("'\(slices)' 폴더의 \(file.lastPathComponent)을 열지 못했어요.") }
            return Source(file: file, image: image)
        }
        guard let width = sources.first?.image.width, sources.allSatisfy({ $0.image.width == width }) else { throw AppError("편집할 이미지를 '\(slices)' 폴더에서 찾지 못했어요.") }
        return sources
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
        keep()
        now.pieces = zip(pieces, tops).flatMap { piece, top -> [Piece] in
            let cut = band.clamped(to: top..<(top + piece.rows.count)), from = piece.rows.lowerBound - top
            guard !cut.isEmpty else { return [piece] }
            return [piece.rows.lowerBound..<(cut.lowerBound + from), (cut.upperBound + from)..<piece.rows.upperBound].filter { !$0.isEmpty }.map { Piece(source: piece.source, rows: $0) }
        }
    }

    mutating func undo() { if let old = history.popLast() { (now, last) = (old, "") } }

    /// 되돌릴 수 있게 지금 모습을 남긴다. `step`이 바로 전과 같으면 이어서 고치는 것으로 본다.
    private mutating func keep(_ step: String = "") {
        if step.isEmpty || step != last { history.append(now) }
        last = step
    }

    func image(_ piece: Piece) -> CGImage? {
        let image = sources[piece.source].image
        return piece.rows.count == image.height ? image : image.cropping(to: CGRect(x: 0, y: piece.rows.lowerBound, width: width, height: piece.rows.count))
    }
}

// MARK: - 글자

extension PageCut {
    /// 글자 하나를 고친다. `step`은 어느 속성인지다.
    mutating func edit(_ id: Int, _ step: String, _ change: (inout TextEdit) -> Void) {
        var next = now.texts[id] ?? TextEdit()
        change(&next)
        let new = next.isEmpty ? nil : next
        guard new != now.texts[id] else { return }
        keep("\(id) \(step)")
        now.texts[id] = new
    }

    /// 이 구역에 새로 넣을 글자의 번호.
    func freshID(_ section: Int) -> Int? { (PageText.added..<1000).lazy.map { section * 1000 + $0 }.first { texts[$0] == nil } }

    /// 새로 넣은 글자를 옮긴다. 다른 구역으로 가면 번호도 바뀐다.
    mutating func move(_ id: Int, to spot: TextSpot, section: Int) -> Int {
        guard var edit = texts[id], let new = section == PageText.section(id) ? id : freshID(section) else { return id }
        keep()
        edit.spot = spot
        now.texts[id] = nil
        now.texts[new] = edit
        return new
    }

    /// 새로 넣다가 비워 둔 글자는 되돌릴 일로 세지 않고 없앤다.
    mutating func dropBlank(_ id: Int) { if let edit = texts[id], edit.spot != nil, edit.text?.trimmed.isEmpty != false { now.texts[id] = nil } }

    /// 페이지의 이 높이에 있는 구역과 그 구역 안에서의 높이.
    func place(at y: Int) -> (section: Int, row: Int)? {
        let y = min(height - 1, max(0, y))
        return zip(pieces, tops).first { $1 <= y && y < $1 + $0.rows.count }.map { ($0.source, $0.rows.lowerBound + y - $1) }
    }

    /// 이 자리의 바탕색.
    func ground(_ section: Int, x: Double, row: Int, size: Double) -> RGB {
        let area = CGRect(x: x, y: Double(row), width: size * 5, height: size * 1.4).intersection(CGRect(x: 0, y: 0, width: width, height: sources[section].image.height))
        var pixel: [UInt8] = [255, 255, 255, 255]
        guard !area.isEmpty, let part = sources[section].image.cropping(to: area), let ctx = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return .white }
        ctx.interpolationQuality = .medium
        ctx.draw(part, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return RGB(r: Double(pixel[0]) / 255, g: Double(pixel[1]) / 255, b: Double(pixel[2]) / 255)
    }

    /// 고친 글자가 아직 이미지에 들어가지 않은 구역.
    var stale: [Int] { sources.indices.filter { i in sources[i].edits != wanted(i) } }
    func wanted(_ i: Int) -> [Int: TextEdit] { texts.filter { PageText.section($0.key) == i } }

    /// 새로 그린 구역으로 바꾼다. 그 사이 글자가 또 바뀌었으면 쓰지 않는다.
    mutating func redraw(_ i: Int, _ edits: [Int: TextEdit], _ drawn: TextSheet.Drawn) {
        guard edits == wanted(i) else { return }
        let old = sources[i]
        now.sources[i] = Source(file: nil, image: drawn.image, edits: edits, layout: drawn.layout)
        now.pieces = pieces.compactMap { piece in
            guard piece.source == i, let layout = old.layout else { return piece }
            // 잘라 낸 자리는 글자가 커지거나 작아진 만큼 함께 옮긴다.
            let top = layout.moved(piece.rows.lowerBound, to: drawn.layout), end = layout.moved(piece.rows.upperBound, to: drawn.layout)
            return end > top ? Piece(source: i, rows: top..<end) : nil
        }
        if pieces.isEmpty { now.pieces = [Piece(source: i, rows: 0..<drawn.image.height)] }
    }

    /// 글자의 자리를 넣는다. 되돌릴 모습에도 넣어 둔다.
    mutating func place(_ layouts: [TextLayout]) {
        let edits = sources.map(\.edits)
        func filled(_ state: State) -> State {
            var state = state
            for i in state.sources.indices where state.sources[i].layout == nil && state.sources[i].edits == edits[i] { state.sources[i].layout = layouts[i] }
            return state
        }
        (now, history) = (filled(now), history.map(filled))
    }

    /// 지금 페이지에 보이는 글자의 자리.
    var boxes: [(id: Int, rect: CGRect)] {
        zip(pieces, tops).flatMap { piece, top in
            (sources[piece.source].layout?.boxes ?? []).filter { piece.rows.contains(Int($0.rect.midY)) }.map { ($0.id, $0.rect.offsetBy(dx: 0, dy: CGFloat(top - piece.rows.lowerBound))) }
        }
    }

    /// 잘라 낸 곳이 없는지.
    var isWhole: Bool { pieces == sources.indices.map { Piece(source: $0, rows: 0..<sources[$0].image.height) } }
}

// MARK: - 저장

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
