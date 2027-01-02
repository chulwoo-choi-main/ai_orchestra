import Foundation

struct ProductInfo {
    var name = ""
    var features = ""
    var shipping = ""
    /// 포장과 웹에서 찾아 확인한 사실(`ProductStudy`). 판매자가 적은 특징과 똑같이 근거로 쓴다.
    var found: [String] = []
    /// 사진의 포장끼리 숫자가 달라 쓰면 안 되는 것.
    var differ: [String] = []

    /// 판매자가 적은 특징.
    var ownLines: [String] {
        features.components(separatedBy: .newlines).map(\.trimmed).filter { !$0.isEmpty }
    }

    /// 판매자가 적은 특징과 찾은 사실. 같은 것은 판매자가 적은 말을 남긴다.
    var featureLines: [String] { ownLines + found.filter { !ownLines.contains($0) } }

    var allText: String { ([name] + featureLines + [shipping]).joined(separator: "\n") }
}
