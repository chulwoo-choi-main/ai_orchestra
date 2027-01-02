import CoreGraphics
import Foundation

/// 상세페이지의 문구와 디자인.
extension CopyWriter {
    /// 문구와 디자인을 함께 정한다. `recent`는 최근에 만든 디자인으로, 같은 모양을 피하는 데 쓴다.
    static func detail(photos: [CGImage], info given: ProductInfo, market: MarketReport?, recent: [String]) async throws -> DetailCopy {
        // 포장과 웹에서 확인한 사실까지 판매자가 적은 사실처럼 쓴다.
        let info = given.told(market), cuts = StageCut.able(photos)
        let plan = DetailPlan.random(recent: recent)
        let prompt = DetailPrompt.text(photoCount: photos.count, info: info, market: market, recent: recent, plan: plan, cuts: cuts)
        var copy: DetailCopy = try await ask(prompt, schema: DetailPrompt.schema, photos: photos)
        if let note = Assistant.note { copy.checkItems.append(note) }
        guard !copy.headline.trimmed.isEmpty, !copy.sections.isEmpty else { throw AppError("AI가 상세페이지 내용을 만들지 못했어요. 다시 시도해 주세요.") }
        if !info.name.trimmed.isEmpty { copy.productName = info.name.trimmed }
        let format = plan.formats.first { $0.id == copy.design.format } ?? plan.formats[0]
        (copy.design.format, copy.design.cut) = (format.id, copy.design.cut.flatMap { cuts.contains($0) ? $0 : nil })
        copy.design.look = format.fitted(plan.look)
        // 잘라 낼 수 없는 자리는 새로 그리게 한다.
        for i in copy.sections.indices {
            copy.sections[i].spots = copy.sections[i].layout == "detail" ? copy.sections[i].spots?.map { spot in
                var spot = spot
                if spot.part.square(from: photos) == nil { spot.photo = -max(0, spot.photo) }
                return spot
            } : nil
        }
        if let food = HealthFood(info, name: copy.productName) {
            copy.heroScene = food.safe(scene: copy.heroScene)
            for i in copy.sections.indices { copy.sections[i].scenes = copy.sections[i].scenes.map(food.safe) }
        }
        tidy(&copy, photo: photos[0], recent: recent)
        PhotoUse.complete(&copy, count: photos.count)
        // 등록한 사진에 치수 화살표를 그을 수 있으면 크기 그림을 새로 그리지 않는다.
        for i in copy.sections.indices where copy.sections[i].layout == "size" && copy.sections[i].photos?.first ?? 0 == 0 {
            if let n = photos.firstIndex(where: { SizeChart.html($0, items: copy.sections[i].items, inner: 740, source: { _ in "" }, text: { $0 }) != nil }) {
                (copy.sections[i].scenes, copy.sections[i].photos) = ([PhotoUse.registered], [n + 1])
            }
        }
        // 답이 되지 않는 질문은 페이지에서 빼고 판매자에게 알린다.
        let vague = ["안내되어 있지", "적혀 있지", "적지 않", "알 수 없", "확인이 필요", "확인해 주세요", "문의해"]
        for faq in copy.faqs where vague.contains(where: { faq.answer.contains($0) }) { copy.checkItems.append("구매자가 궁금해할 질문이에요. 답을 특징에 적어 주세요: \(faq.question)") }
        copy.faqs.removeAll { faq in vague.contains { faq.answer.contains($0) } }
        copy.checkItems += unused(info, in: text(of: copy)) + (market?.study?.notes ?? [])
        return copy
    }

    /// 판매자가 특징에 적은 숫자 중 페이지에 안 쓰인 것을 알린다. 가격은 일부러 뺀 것이므로 알리지 않는다.
    static func unused(_ info: ProductInfo, in page: String) -> [String] {
        func numbers(_ s: String) -> [String] { s.matches(of: #/[0-9][0-9,]*(?:\.[0-9]+)?(?![0-9,.]*\s*[천만]?\s*원)/#).map { $0.output.replacingOccurrences(of: ",", with: "") } }
        let used = Set(numbers(page))
        return info.ownLines.filter { !numbers($0).allSatisfy(used.contains) }.map { "적어 주신 정보의 숫자가 페이지에 빠졌어요: \($0)" }
    }

    static func text(of copy: ShortsCopy) -> String {
        (copy.scenes.map { $0.label + " " + $0.caption + " " + $0.sub + " " + $0.narration } + [copy.youtubeText, copy.instagramText]).joined(separator: "\n")
    }
    static func text(of copy: DetailCopy) -> String {
        ([copy.headline, copy.subheadline] + (copy.highlights ?? []) + copy.sections.flatMap { [$0.label, $0.title, $0.body] + $0.items }
            + copy.faqs.map { $0.question + " " + $0.answer } + copy.specs.map { $0.label + " " + $0.value }).joined(separator: "\n")
    }
}
