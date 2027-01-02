import CoreGraphics
import Foundation

/// 다 쓴 문구를 다듬고, 사실과 대조하고, 비거나 겹친 자리를 정리한다.
extension CopyWriter {
    /// 먼저 밋밋한 문구를 다듬고, 다듬은 문구까지 사실과 대조한다. `then`은 다듬은 뒤 대조하기 전에 할 일이다.
    private static func corrected<Copy: SellingCopy>(_ draft: Copy, info: ProductInfo, photos: [CGImage], then: (inout Copy) async -> Void = { _ in }) async throws -> (Copy, [String]) {
        var copy = draft
        let better = await polish(copy.lines, info: info, photos: photos)
        copy.rewrite { polished.contains($0) ? better[$1.trimmed] ?? $1 : $1 }
        await then(&copy)
        let food = HealthFood(info, name: copy.productName)
        let dosage = Dosage(info, name: copy.productName), before = copy.lines.map(\.text)
        let (fixes, note) = await fixes(before, info: info, food: food, dosage: dosage, photos: photos)
        try Task.checkCancellation()
        copy.rewrite { _, text in
            let text = withoutForeign(withoutGaps(withoutLimit(fixes[text.trimmed] ?? text, info: info)), info: info)
            let safe = food?.withoutBanned(text) ?? text
            return dosage?.withoutInvented(safe) ?? safe
        }
        return (copy, note + (dosage?.notes(draft: (draft.lines.map(\.text) + before).joined(separator: "\n"), text: copy.lines.map(\.text).joined(separator: "\n")) ?? []))
    }

    static func checked(_ copy: ShortsCopy, info: ProductInfo, photos: [CGImage]) async throws -> ShortsCopy {
        var (copy, note) = try await corrected(copy, info: info, photos: photos, then: fitVoices)
        // 자막이 비면 음성을, 음성이 비면 자막을 쓴다. 둘 다 비면 장면 번호가 이미지와 어긋나지 않게 상품명을 쓴다.
        for i in copy.scenes.indices {
            if copy.scenes[i].caption.isEmpty { copy.scenes[i].caption = copy.scenes[i].narration.isEmpty ? copy.productName : copy.scenes[i].narration }
        }
        // 작은 설명이 자막을 그대로 되풀이하면 뺀다.
        for i in copy.scenes.indices {
            let caption = copy.scenes[i].caption.filter { !$0.isWhitespace && $0 != "*" }
            if copy.scenes[i].sub.split(whereSeparator: { $0.isWhitespace || "·,.".contains($0) }).allSatisfy({ caption.contains($0) }) { copy.scenes[i].detail = "" }
        }
        // 마지막 장면은 상품명을 따로 보여 주므로 작은 설명에서 되풀이하지 않는다.
        if let last = copy.scenes.indices.last, copy.scenes[last].sub.trimmed == copy.productName.trimmed { copy.scenes[last].detail = "" }
        if copy.youtubeTitle.isEmpty { copy.youtubeTitle = copy.productName }
        let food = HealthFood(info, name: copy.productName)
        if food?.kind == .functional { copy.addDisclaimer() }
        let text = text(of: copy)
        copy.checkItems = (food?.notes(for: text) ?? []) + note + unsupportedClaims(in: text, info: info) + copy.checkItems
        return copy
    }

    static func checked(_ copy: DetailCopy, info: ProductInfo, photos: [CGImage]) async throws -> DetailCopy {
        var (copy, note) = try await corrected(copy, info: info, photos: photos)
        if copy.headline.isEmpty { copy.headline = copy.productName }
        copy.highlights?.removeAll(where: \.isEmpty)
        // 다듬다가 같은 말이 겹친 항목은 하나만 남긴다. 사진 설명은 사진과 짝이므로 그대로 둔다.
        for i in copy.sections.indices where !DetailLayout.photoLists.contains(copy.sections[i].layout) {
            var seen = Set<String>()
            copy.sections[i].items = copy.sections[i].items.filter { !$0.isEmpty && seen.insert($0).inserted }
        }
        // 고치다가 본문이 제목과 같아지면 한 번만 보여 준다.
        for i in copy.sections.indices where copy.sections[i].body.trimmed == copy.sections[i].title.trimmed { copy.sections[i].body = "" }
        // 표에는 값만 적는다. "흰색으로 보여요"처럼 사진을 보고 짐작한 말은 뺀다.
        copy.specs.removeAll { $0.value.isEmpty || $0.label.isEmpty || $0.value.contains(#/보여요|보입니다|보이는|보임/#) }
        copy.faqs.removeAll { $0.question.isEmpty || $0.answer.isEmpty }
        let food = HealthFood(info, name: copy.productName), text = text(of: copy)
        if let food { copy.specs = food.complete(copy.specs) }
        copy.checkItems = (food?.notes(for: text) ?? []) + note + unsupportedClaims(in: text, info: info) + copy.checkItems
        return copy
    }
}
