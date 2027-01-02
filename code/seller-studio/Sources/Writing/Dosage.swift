import Foundation

/// 먹는 상품의 섭취 횟수와 양. 판매자가 적었거나 포장과 웹에서 확인한 것만 문구에 쓴다.
/// "하루 한 번"처럼 흔한 말도 실제 먹는 법과 다르면 잘못된 안내가 된다.
struct Dosage: Sendable {
    static let rule = "먹거나 바르는 횟수와 양(\"하루 한 번\", \"매일 한 포\", \"한 포씩\", \"아침저녁으로\")은 판매자가 적은 정보나 찾은 사실에 있을 때만, 거기 적힌 대로 씁니다. 사진만 보고 짐작하지 않습니다. 없으면 횟수와 양을 빼고 \"아침 식탁에서\", \"챙기는 시간\"처럼 때와 자리로만 말합니다."

    private static let count = #"[0-9]+(?:\s*[~\-]\s*[0-9]+)?|한두|두세|서너|다섯|여섯|한|두|세|네|[일이삼](?=\s*회)"#
    private static let unit = #"번(?!째|호)|차례|회(?![가-힣]*[사원])|포(?![인장근함기스토도])|정(?![도말성리해])|알(?![려아맞고])|캡슐|스틱|스푼|스쿱|환|봉지?(?!투)|병|잔|구미|젤리|개(?!월)"#
    private static let day = #"(?:하루|매일|날마다|일일|1일)"#
    private static let numbers = ["한": "1", "일": "1", "두": "2", "이": "2", "세": "3", "삼": "3", "네": "4", "다섯": "5", "여섯": "6", "한두": "1~2", "두세": "2~3", "서너": "3~4", "하나": "1", "둘": "2", "셋": "3"]

    /// 문구에서 하루에 먹는 횟수나 양을 말한 곳.
    private static var daily: Regex<AnyRegexOutput> { try! Regex("\(day)(?:에|마다)?[\\s,*]*(?:(?:딱|단|꼭|총|최대)\\s*)?(?:(\(count))\\s*(\(unit))|(하나|둘|셋))(?:씩|만|쯤)?") }
    /// 한 번에 먹는 양으로 읽힐 수 있는 말.
    private static var serving: Regex<AnyRegexOutput> { try! Regex("(?:^|[^가-힣0-9])(한두|두세|한|두|세|네)\\s*(포|정|알|캡슐|스틱|스푼|스쿱|환|봉지?)(?=씩|이?면|만|부터|[\\s,.?!*'\"]|$)") }

    /// "1회", "2정". 이름이 달라도 같은 것은 하나로 본다.
    private let allowed: Set<String>
    private let amounts: Set<String>

    /// 먹는 상품이 아니면 없다. `name`은 판매자가 상품명을 적지 않았을 때 AI가 지은 이름이다.
    init?(_ info: ProductInfo, name: String = "") {
        guard HealthFood.isTaken(name: info.name.trimmed.isEmpty ? name : info.name, text: info.allText + "\n" + name) else { return nil }
        var allowed = Set<String>(), amounts = Set<String>()
        for line in info.featureLines + [info.name] {
            let line = Self.digits(line)
            func pairs(_ pattern: String) -> [(number: String, unit: String)] {
                line.matches(of: try! Regex(pattern)).map { (Self.number($0.output[1].substring!), Self.unit($0.output[2].substring!)) }
            }
            let days = pairs("\(Self.day)[^0-9\\n]{0,14}?([0-9]+(?:\\s*[~\\-]\\s*[0-9]+)?)\\s*(\(Self.unit))")
            let takes = pairs("[0-9]\\s*(?:회|번)(?:에|당)?[\\s,:]*([0-9]+(?:\\s*[~\\-]\\s*[0-9]+)?)(?!\\s*(?:회|번|차례))\\s*(\(Self.unit))")
            allowed.formUnion(days.map { $0.number + $0.unit })
            // "1일 2회, 1회 1정"이면 하루 2정이다.
            for day in days where day.unit == "회" {
                for take in takes {
                    if day.number == "1" { allowed.insert(take.number + take.unit) } else if let n = Int(day.number), let m = Int(take.number) { allowed.insert("\(n * m)\(take.unit)") }
                }
            }
            amounts.formUnion(pairs("([0-9]+)\\s*(\(Self.unit))").map { $0.number + $0.unit })
        }
        (self.allowed, self.amounts) = (allowed, amounts)
    }

    /// "한 포"를 "1포"로 바꾼다.
    private static func digits(_ text: String) -> String {
        text.replacing(try! Regex("(^|[^가-힣])(\(count))\\s*(\(unit))")) { $0.output[1].substring! + number($0.output[2].substring!) + $0.output[3].substring! }
    }
    private static func number(_ text: Substring) -> String {
        let plain = text.filter { !$0.isWhitespace }.replacingOccurrences(of: "-", with: "~")
        return numbers[plain] ?? plain
    }
    private static func unit(_ text: Substring) -> String {
        switch text {
        case "번", "차례": "회"
        case "스틱", "봉", "봉지": "포"
        case "알": "정"
        default: String(text)
        }
    }

    private func isKnown(_ match: Regex<AnyRegexOutput>.Match) -> Bool {
        // "하루 하나"는 무엇을 세는지 말하지 않으므로 개수만 본다.
        if let one = match.output[3].substring { return allowed.contains { $0.hasPrefix(Self.number(one)) && !$0.hasSuffix("회") && $0.dropFirst().first?.isNumber != true } }
        return allowed.contains(Self.number(match.output[1].substring!) + Self.unit(match.output[2].substring!))
    }

    /// 적히지 않은 하루 섭취 횟수와 양.
    func invented(in text: String) -> [String] { text.matches(of: Self.daily).filter { !isKnown($0) }.map { String(text[$0.range]).replacingOccurrences(of: "*", with: "") } }

    /// 적히지 않은 한 번 먹는 양. 포장 하나를 가리키는 말일 때도 있어 지우지 않고 알린다.
    func unsure(in text: String) -> [String] {
        text.matches(of: Self.serving).filter { !amounts.contains(Self.number($0.output[1].substring!) + Self.unit($0.output[2].substring!)) }.map { String(text[$0.output[1].range!.lowerBound..<$0.range.upperBound]) }
    }

    /// 적히지 않은 하루 섭취 횟수를 뺀다. 조사가 붙어 그 말만 빼면 어색해지는 문장은 통째로 뺀다.
    func withoutInvented(_ text: String) -> String {
        guard !invented(in: text).isEmpty else { return text }
        return text.components(separatedBy: "\n").compactMap { line in
            guard !invented(in: line).isEmpty else { return line }
            let left = line.replacing(#/([.!?])\s+/#) { "\($0.output.1)\n" }.components(separatedBy: "\n").compactMap(cut).joined(separator: " ")
            return left.isEmpty ? nil : left
        }.joined(separator: "\n")
    }

    private func cut(_ sentence: String) -> String? {
        var text = sentence
        while let match = text.matches(of: Self.daily).first(where: { !isKnown($0) }) {
            if let next = text[match.range.upperBound...].first(where: { $0 != "*" }), next.isLetter || next.isNumber { return nil }
            text.replaceSubrange(match.range, with: "")
            if text.filter({ $0 == "*" }).count % 2 == 1 { text.removeAll { $0 == "*" } }
        }
        text = text.replacing("**", with: "").replacing(#/\s{2,}/#, with: " ").replacing(#/^[\s,·]+|[\s,·]+$/#, with: "")
        return text.contains(where: \.isLetter) ? text : nil
    }

    /// 판매자에게 알릴 말. `draft`는 고치기 전, `text`는 다 고친 문구다.
    func notes(draft: String, text: String) -> [String] {
        var notes: [String] = []
        if !invented(in: draft).isEmpty { notes.append("적지 않은 섭취 횟수를 문구에서 뺐어요. 넣으려면 포장에 적힌 대로 특징에 적어 주세요(예: 1일 1회, 1회 1포).") }
        let left = NSOrderedSet(array: unsure(in: text)).array.compactMap { $0 as? String }
        if !left.isEmpty { notes.append("한 번에 먹는 양으로 읽힐 수 있는 말이 있어요: \(left.joined(separator: ", ")). 포장에 적힌 양과 같은지 확인해 주세요.") }
        return notes
    }
}

extension ProductInfo {
    /// 숏폼은 조사한 사실을 쓰지 않지만, 포장과 웹에서 확인한 먹는 법은 근거로 쓴다.
    func dosed(_ market: MarketReport?) -> ProductInfo {
        var info = self
        info.found = (market?.study?.lines ?? []).filter { $0.contains(#/섭취 ?(?:량|방법)|(?:하루|매일|[1일]일).{0,14}(?:회|번|포|정|알|캡슐|스틱|스푼|스쿱|환|개)/#) }
        return info
    }
}
