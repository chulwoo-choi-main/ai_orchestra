import CoreGraphics
import Foundation

/// 등록한 사진에서 상품을 가리거나 눈에 거슬리는 것(워터마크, 날짜, 스티커, 먼지, 머리카락, 비닐)을 찾아 지운다.
/// 이미지 모델은 사진 전체를 다시 그리면서 고리 같은 부품까지 지울 때가 있다. 그래서 지울 자리만 바꾸고, 상품이 그대로인지 견준 뒤에 쓴다.
enum PhotoCleaner {
    /// 사진 하나를 살핀 결과. `removed`는 지운 것, `left`는 지우지 못해 그대로 둔 것이다.
    struct Result: Sendable { var image: CGImage?; var removed: [String] = []; var left: [String] = [] }

    /// 지울 것 하나.
    struct Mark: Sendable { let name: String; let look: String; let keep: String; let wrap: Bool; let box: CGRect
        func place(in photo: CGImage) -> CGRect { box.place(in: photo) }
    }

    /// `keys`는 사진마다 다른 이름표. 한 번 살핀 사진은 다시 살피지 않는다. 결과는 사진과 같은 순서다.
    static func clean(photos: [CGImage], keys: [String], step: @escaping @Sendable (String) -> Void) async throws -> [Result] {
        var results = keys.map(CleanStore.load)
        let new = results.indices.filter { results[$0] == nil }
        guard !new.isEmpty else { return results.map { $0! } }
        return try await WorkLog.step("사진의 이물질 확인") {
            step("사진에서 워터마크와 이물질을 찾고 있어요")
            let marks = try await find(new.map { photos[$0] })
            for (n, i) in new.enumerated() where marks[n].isEmpty { results[i] = Result() }
            var waiting = new.indices.filter { !marks[$0].isEmpty }
            if !waiting.isEmpty {
                let targets = new.map { photos[$0] }, count = waiting.count
                // 한 번에 깨끗이 지워지지 않으면 한 번만 다시 해 본다.
                for _ in 0..<2 where !waiting.isEmpty {
                    step("사진 \(count)장에서 워터마크와 이물질을 지우고 있어요\n한 곳에 10~30초쯤 걸려요")
                    let made = try await erase(waiting.map { (targets[$0], marks[$0]) })
                    let good = try await verify(waiting.enumerated().compactMap { k, n in made[k].map { (n, targets[n], $0, marks[n]) } })
                    for n in waiting where good.contains(n) { results[new[n]] = Result(image: made[waiting.firstIndex(of: n)!], removed: marks[n].map(\.name)) }
                    waiting.removeAll { good.contains($0) }
                }
                for n in waiting { results[new[n]] = Result(left: marks[n].map(\.name)) }
            }
            for i in new { CleanStore.save(results[i]!, keys[i]) }
            return results.map { $0! }
        }
    }

    /// 지운 사진을 썼다는 말의 첫머리. 결과물에 AI 보정 안내를 넣을지도 이것으로 안다.
    private static let mark = "등록한 사진에서 지웠어요"
    static func isUsed(_ items: [String]) -> Bool { items.contains { $0.hasPrefix(mark) } }

    /// 판매자에게 알릴 말.
    static func notes(_ results: [Result]) -> [String] {
        func list(_ pick: (Result) -> [String]) -> String {
            results.enumerated().filter { !pick($0.element).isEmpty }.map { "\($0.offset + 1)번 사진의 \(pick($0.element).joined(separator: ", "))" }.joined(separator: " / ")
        }
        let removed = list(\.removed), left = list(\.left)
        return [removed.isEmpty ? nil : "\(mark): \(removed). 상품이 실제와 같은지 확인해 주세요.",
                left.isEmpty ? nil : "깨끗하게 지우지 못해 원본을 그대로 썼어요: \(left)"].compactMap { $0 }
    }
}
