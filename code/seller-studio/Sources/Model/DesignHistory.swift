import Foundation

/// 최근에 만든 디자인. 다음 상품이 비슷해지지 않게 한다.
struct DesignHistory {
    static let detail = DesignHistory(key: "recentDesigns"), shorts = DesignHistory(key: "recentShorts")
    let key: String
    var recent: [String] { UserDefaults.standard.stringArray(forKey: key) ?? [] }
    func add(_ signature: String) { UserDefaults.standard.set(Array((recent + [signature]).suffix(Settings.designHistory)), forKey: key) }
}
