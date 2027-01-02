import Foundation

/// 올린 사진과 적은 상품 정보를 이 맥에 저장해, 앱을 껐다 켜도 이어서 쓰게 한다.
enum DraftStore {
    private struct Saved: Codable {
        struct Item: Codable { var digest: String, isMade: Bool }
        var name: String, features: String, shipping: String, photos: [Item]
    }

    private static let folder = AppFolder.named("draft")
    private static let queue = DispatchQueue(label: "seller-studio.draft")
    private static var list: URL { folder.appendingPathComponent("draft.json") }
    private static func file(_ digest: String) -> URL { folder.appendingPathComponent("\(digest).jpg") }

    /// 새로 넣은 사진만 쓰고, 뺀 사진은 지운다. 저장하지 못해도 하던 일은 멈추지 않는다.
    static func save(_ photos: [Photo], _ info: ProductInfo) { queue.async { write(photos, info) } }
    /// 앱이 꺼지기 전에 저장을 마친다.
    static func saveNow(_ photos: [Photo], _ info: ProductInfo) { queue.sync { write(photos, info) } }

    private static func write(_ photos: [Photo], _ info: ProductInfo) {
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            for photo in photos where !fm.fileExists(atPath: file(photo.digest).path) { try photo.image.jpeg(quality: 0.97)?.write(to: file(photo.digest), options: .atomic) }
            let saved = Saved(name: info.name, features: info.features, shipping: info.shipping, photos: photos.map { .init(digest: $0.digest, isMade: $0.isMade) })
            try JSONEncoder().encode(saved).write(to: list, options: .atomic)
            let used = Set(photos.map { file($0.digest).lastPathComponent })
            for old in try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) where old.pathExtension == "jpg" && !used.contains(old.lastPathComponent) { try fm.removeItem(at: old) }
        } catch { CommandLog.note("[입력 저장 실패] \(error.localizedDescription)") }
    }

    /// 저장한 것이 없으면 nil. 열 수 없는 사진은 뺀다.
    static func load() -> (photos: [Photo], info: ProductInfo)? {
        guard let data = try? Data(contentsOf: list), let saved = try? JSONDecoder().decode(Saved.self, from: data) else { return nil }
        // 이물질을 지운 결과를 다시 찾을 수 있게, 처음 넣은 파일의 이름표를 그대로 쓴다.
        let photos = saved.photos.compactMap { item in Photo.load(file(item.digest)).map { Photo(digest: item.digest, image: $0.image, isMade: item.isMade) } }
        return (photos, ProductInfo(name: saved.name, features: saved.features, shipping: saved.shipping))
    }
}
