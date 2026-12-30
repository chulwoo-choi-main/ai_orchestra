import Foundation

/// 지운 사진을 이 맥에 저장해, 같은 사진은 다시 살피지 않는다.
enum CleanStore {
    private struct Record: Codable { var removed: [String]; var left: [String] }
    private static let folder = AppFolder.named("cleaned")
    private static func files(_ key: String) -> (record: URL, image: URL) { (folder.appendingPathComponent(key + ".json"), folder.appendingPathComponent(key + ".jpg")) }

    static func load(_ key: String) -> PhotoCleaner.Result? {
        guard !key.isEmpty, let data = try? Data(contentsOf: files(key).record), let record = try? JSONDecoder().decode(Record.self, from: data) else { return nil }
        let image = Photo.load(files(key).image)?.image
        // 지웠다고 적혀 있는데 사진이 없으면 다시 한다.
        return record.removed.isEmpty || image != nil ? .init(image: image, removed: record.removed, left: record.left) : nil
    }

    static func save(_ result: PhotoCleaner.Result, _ key: String) {
        guard !key.isEmpty, let data = try? JSONEncoder().encode(Record(removed: result.removed, left: result.left)) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let image = result.image { guard (try? image.jpeg(quality: 0.95)?.write(to: files(key).image, options: .atomic)) != nil else { return } }
        try? data.write(to: files(key).record, options: .atomic)
    }

    static func remove(_ key: String) {
        guard !key.isEmpty else { return }
        for url in [files(key).record, files(key).image] { try? FileManager.default.removeItem(at: url) }
    }
}
