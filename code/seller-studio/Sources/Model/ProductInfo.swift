import Foundation

struct ProductInfo {
    var name = ""
    var features = ""
    var shipping = ""

    var featureLines: [String] {
        features.components(separatedBy: .newlines).map(\.trimmed).filter { !$0.isEmpty }
    }

    var allText: String { [name, features, shipping].joined(separator: "\n") }
}
