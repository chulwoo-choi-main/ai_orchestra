import CryptoKit
import Foundation

/// 비교 결과를 이 맥에 저장해, 앱을 껐다 켜도 같은 상품이면 다시 찾지 않는다. 가격과 상품은 바뀌므로 정한 날이 지나면 새로 찾는다.
enum MarketStore {
    private static let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/SellerStudio/market")

    /// 사진, 상품명, 특징이 모두 같을 때만 같은 상품으로 본다. 열쇠가 비면 저장하지 않는다.
    private static func file(_ key: String) -> URL? {
        key.isEmpty ? nil : folder.appendingPathComponent(SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined() + ".json")
    }

    static func load(_ key: String) -> MarketReport? {
        guard let file = file(key), let made = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
              Date().timeIntervalSince(made) < Double(Settings.marketKeepDays) * 86_400, let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(MarketReport.self, from: data)
    }

    /// 저장하지 못해도 만들던 작업은 이어 간다.
    static func save(_ report: MarketReport, _ key: String) {
        guard let file = file(key), let data = try? JSONEncoder().encode(report) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }

    static func remove(_ key: String) { file(key).map { try? FileManager.default.removeItem(at: $0) } }
}
