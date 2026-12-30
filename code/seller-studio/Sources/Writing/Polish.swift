import CoreGraphics
import Foundation

/// 문구를 자연스러운 광고 말투로 다듬는다.
extension CopyWriter {
    static let polished: Set<String> = ["제목", "설명", "본문", "자막", "음성", "항목", "디테일", "영상 제목"]

    /// 뻔하거나 정보만 읊는 문구를 사고 싶어지는 말로 고친다. 실패하면 처음 문구를 그대로 쓴다.
    static func polish(_ lines: [(kind: String, text: String)], info: ProductInfo, photos: [CGImage]) async -> [String: String] {
        struct Reply: Codable { struct Item: Codable { var number: Int; var better: String }; var items: [Item] }
        let targets = lines.filter { polished.contains($0.kind) }
        guard !targets.isEmpty else { return [:] }
        var texts = targets.map(\.text), done = Set<Int>()
        // 한 번에 다 고치지 못하고 빠뜨릴 때가 있어, 빠진 본문과 여전히 설명서 같은 문구만 한 번 더 맡긴다.
        for round in 1...2 {
            let again = repeated(targets.indices.filter { targets[$0].kind != "항목" }.map { texts[$0] })
            let dull = targets.indices.filter { isDull(texts[$0]) || hasForeign(texts[$0]) }
            let todo = round == 1 ? dull : targets.indices.filter { dull.contains($0) || (["본문", "음성"].contains(targets[$0].kind) && !done.contains($0)) }
            if (round == 2 && todo.isEmpty) || Task.isCancelled { break }
            let prompt = polishPrompt(targets.map(\.kind), texts: texts, repeated: again, todo: todo, first: round == 1, info: info)
            let reply: Reply? = try? await ask(prompt, schema: Schema.object([("items", Schema.array(Schema.object([("number", Schema.integer), ("better", Schema.string)])))]), photos: Array(photos.prefix(2)), effort: "medium", side: 512)
            for item in reply?.items ?? [] where targets.indices.contains(item.number - 1) && !item.better.trimmed.isEmpty {
                let n = item.number - 1, kind = targets[n].kind, old = targets[n].text
                var better = clean(item.better)
                // 고치면서 부분 이름이 빠지면 원래 이름을 다시 붙인다.
                if kind == "디테일", !better.contains(":"), let colon = old.firstIndex(of: ":") { better = "\(old[..<colon]): \(better)" }
                // 숫자가 사라지거나 자리에 비해 길어진 문구는 받지 않는다.
                func numbers(_ s: String) -> Set<String> { Set(s.matches(of: #/[0-9]+/#).map { String($0.output) }) }
                let limit = ["제목": 26, "자막": 22, "설명": 48, "항목": 30, "디테일": 80][kind] ?? 400
                if hasForeign(better) || showsGap(better) { continue }
                if kind != "음성", !numbers(old).isSubset(of: numbers(better)) || better.count > max(limit, old.count) { continue }
                texts[n] = old.contains("\n") ? better.replacingOccurrences(of: " / ", with: "\n") : better
                done.insert(n)
            }
            CommandLog.note("[다듬기 \(round)] 문구 \(targets.count)개 중 \(reply.map { "\($0.items.count)개 답함" } ?? "실패"), 지금까지 \(done.count)개 고침, 되풀이 \(again.count), 꼭 고칠 것 \(todo.count)")
        }
        return Dictionary(done.map { (targets[$0].text, texts[$0]) }, uniquingKeysWith: { a, _ in a })
    }

    /// 상품 대신 정보를 읽거나 고르는 일을 말하는 문구.
    private static func isDull(_ text: String) -> Bool {
        text.contains(#/(확인|참고|비교|선택)(할 수|하고|해 보|해보|하세요|해 주|해요|하기|하게)|살펴(볼|보)|궁금|안내되어|안내돼|알아둘|알고 (둘|두|있|싶|선택|고|나)|정보(도|를|가) |표시했|맞춰 보|기준으로/#)
    }

    /// 세 문구 이상에 똑같이 나오는 세 낱말 이상의 말을 찾는다. 긴 것부터 여섯 개까지 돌려준다.
    static func repeated(_ texts: [String]) -> [String] {
        let lines = texts.map { $0.replacing(#/[^0-9A-Za-z가-힣%\s]/#, with: "").split(whereSeparator: \.isWhitespace).map(String.init) }
        var found: [String] = []
        for size in stride(from: 6, through: 3, by: -1) {
            var count: [String: Int] = [:]
            for words in lines where words.count >= size {
                for part in Set((0...(words.count - size)).map { words[$0..<($0 + size)].joined(separator: " ") }) { count[part, default: 0] += 1 }
            }
            for part in count.filter({ $0.value >= 3 }).sorted(by: { ($0.value, $1.key) > ($1.value, $0.key) }).map(\.key) {
                let words = Set(part.split(separator: " "))
                if !found.contains(where: { words.intersection($0.split(separator: " ")).count >= 2 }) { found.append(part) }
            }
        }
        return Array(found.prefix(6))
    }
}
