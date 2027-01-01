import CryptoKit
import Foundation

/// 앱이 이 맥에 저장해 두고 다시 쓰는 것을 넣는 폴더.
enum AppFolder {
    static let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/SellerStudio")
    static func named(_ name: String) -> URL { root.appendingPathComponent(name) }
    /// 모델 설치를 끝까지 마친 폴더인지. 설치 스크립트가 시작할 때 표시를 두고 마치면 지운다.
    static func isWhole(_ engine: URL) -> Bool { !FileManager.default.fileExists(atPath: engine.appendingPathComponent(".installing").path) }
}

extension Data {
    /// 내용이 같은지 알아보는 이름표(SHA-256).
    var digest: String { SHA256.hash(data: self).map { String(format: "%02x", $0) }.joined() }
}
