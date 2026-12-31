import Foundation

extension CopyWriter {
    /// 판매자가 적지 않은 숫자와 위험한 표현을 찾아 확인할 내용으로 알려 준다.
    static func unsupportedClaims(in text: String, info: ProductInfo) -> [String] {
        let text = text.replacingOccurrences(of: HealthFood.disclaimer, with: "")
        let source = info.allText
        let plain = source.replacingOccurrences(of: ",", with: "")
        var items: [String] = []
        let numbers = text.matches(of: #/[0-9][0-9,.]*/#).map { String($0.output).trimmingCharacters(in: CharacterSet(charactersIn: ",.")) }
        var known = Set(plain.matches(of: #/[0-9]+(\.[0-9]+)?/#).map { String($0.output.0) })
        // "5만원"과 "50,000원"은 같은 값이다.
        for m in plain.matches(of: #/([0-9]+)만/#) { if let n = Int(m.output.1) { known.insert(String(n * 10000)) } }
        for n in known { if let v = Int(n), v >= 10000, v % 10000 == 0 { known.insert(String(v / 10000)) } }
        let unknown = NSOrderedSet(array: numbers.filter { !known.contains($0.replacingOccurrences(of: ",", with: "")) })
        if unknown.count > 0 {
            items.append("적지 않은 숫자가 문구에 있어요: \(unknown.map { "\($0)" }.joined(separator: ", ")). 맞는지 확인해 주세요.")
        }
        // 배송비와 무료배송 기준이 아닌 금액은 상품 가격일 수 있다.
        func amounts(_ text: String) -> [(String, Int)] {
            text.replacingOccurrences(of: ",", with: "").matches(of: #/([0-9]+)(만|천)?\s*원/#).compactMap { m in
                Int(m.output.1).map { (String(m.output.0), $0 * (m.output.2 == "만" ? 10000 : m.output.2 == "천" ? 1000 : 1)) }
            }
        }
        let fees = Set(amounts(info.shipping).map(\.1)), prices = NSOrderedSet(array: amounts(text).filter { !fees.contains($0.1) }.map(\.0))
        if prices.count > 0 { items.append("상품 가격으로 보이는 금액이 문구에 있어요: \(prices.map { "\($0)" }.joined(separator: ", ")). 필요 없으면 지워 주세요.") }
        if hasForeign(text), !hasForeign(source) { items.append("문구에 일본어나 한자가 섞여 있어요. 한글로 고쳐 주세요.") }
        let risky = ["1위", "최저가", "최고급", "인증", "특허", "무료배송", "무료 배송", "할인", "한정", "후기", "만족도", "국민", "인기", "베스트셀러", "친환경", "무독성",
                     "항균", "방수", "식기세척기", "전자레인지", "수제", "핸드메이드", "국내산", "국산", "정품", "의료", "치료", "효능", "보온", "보냉"]
        let found = risky.filter { text.contains($0) && !source.contains($0) }
        if !found.isEmpty {
            items.append("적지 않은 내용이 문구에 있어요: \(found.joined(separator: ", ")). 사실이 아니면 지워 주세요.")
        }
        return items
    }
}
