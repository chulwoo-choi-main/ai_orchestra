import CoreGraphics
import Foundation

/// 편집을 마친 뒤에도 이어서 고칠 수 있게 남기는 기록. 결과 폴더 안의 숨은 폴더에 둔다.
struct PageRecord {
    static let name = ".편집 기록"
    private struct Saved: Codable { let pieces: [PageCut.Piece], texts: [Int: TextEdit], redrawn: [Int] }

    let pieces: [PageCut.Piece], texts: [Int: TextEdit]
    /// 글자를 고쳐 새로 그린 구역의 번호와 이미지.
    let redrawn: [Int: URL]

    init?(folder: URL) {
        let dir = folder.appendingPathComponent(Self.name)
        guard let data = try? Data(contentsOf: Self.list(dir)), let saved = try? JSONDecoder().decode(Saved.self, from: data), !saved.pieces.isEmpty else { return nil }
        (pieces, texts) = (saved.pieces, saved.texts)
        redrawn = Dictionary(uniqueKeysWithValues: Set(saved.redrawn).map { ($0, Self.image($0, dir)) })
    }

    /// 처음 페이지의 구역과 번호가 맞는지.
    func fits(_ sources: [PageCut.Source]) -> Bool {
        (pieces.map(\.source) + redrawn.keys + texts.keys.map(PageText.section)).allSatisfy(sources.indices.contains) && pieces.allSatisfy { $0.rows.lowerBound >= 0 && !$0.rows.isEmpty }
    }

    static func write(_ cut: PageCut, in folder: URL) throws {
        let dir = folder.appendingPathComponent(name), redrawn = cut.sources.indices.filter { !cut.sources[$0].edits.isEmpty }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for i in redrawn {
            if let old = cut.sources[i].file { try FileManager.default.copyItem(at: old, to: image(i, dir)) } else { try DetailRenderer.save(cut.sources[i].image, to: image(i, dir)) }
        }
        try JSONEncoder().encode(Saved(pieces: cut.pieces, texts: cut.texts, redrawn: redrawn)).write(to: list(dir))
    }

    private static func list(_ dir: URL) -> URL { dir.appendingPathComponent("page.json") }
    private static func image(_ i: Int, _ dir: URL) -> URL { dir.appendingPathComponent("\(i).jpg") }
}
