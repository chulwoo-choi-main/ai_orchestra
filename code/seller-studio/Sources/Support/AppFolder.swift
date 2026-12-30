import CryptoKit
import Foundation

/// 앱이 이 맥에 저장해 두고 다시 쓰는 것을 넣는 폴더.
enum AppFolder {
    static let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/SellerStudio")
    static func named(_ name: String) -> URL { root.appendingPathComponent(name) }
}

extension Data {
    /// 내용이 같은지 알아보는 이름표(SHA-256).
    var digest: String { SHA256.hash(data: self).map { String(format: "%02x", $0) }.joined() }
}
