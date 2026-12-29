import CoreGraphics
import Foundation

/// 상세페이지의 문구와 디자인.
extension CopyWriter {
    /// 문구와 디자인을 함께 정한다. `recent`는 최근에 만든 디자인으로, 같은 모양을 피하는 데 쓴다.
    static func detail(photos: [CGImage], info: ProductInfo, market: MarketReport?, recent: [String]) async throws -> DetailCopy {
        let plan = DetailPlan.random(recent: recent)
        let prompt = DetailPrompt.text(photoCount: photos.count, info: info, market: market, recent: recent, plan: plan)
        var copy: DetailCopy = try await ask(prompt, schema: DetailPrompt.schema, photos: photos)
        if let note = Assistant.note { copy.checkItems.append(note) }
        guard !copy.headline.trimmed.isEmpty, !copy.sections.isEmpty else { throw AppError("AI가 상세페이지 내용을 만들지 못했어요. 다시 시도해 주세요.") }
        if !info.name.trimmed.isEmpty { copy.productName = info.name.trimmed }
        copy.design.look = plan.look
        // 잘라 낼 수 없는 자리는 새로 그리게 한다.
        for i in copy.sections.indices {
            copy.sections[i].spots = copy.sections[i].layout == "detail" ? copy.sections[i].spots?.map { spot in
                var spot = spot
                if spot.part.square(from: photos) == nil { spot.photo = 0 }
                return spot
            } : nil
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
        copy.checkItems += unused(info, in: text(of: copy))
        return copy
    }

    /// 판매자가 특징에 적은 숫자 중 페이지에 안 쓰인 것을 알린다. 가격은 일부러 뺀 것이므로 알리지 않는다.
    static func unused(_ info: ProductInfo, in page: String) -> [String] {
        func numbers(_ s: String) -> [String] { s.matches(of: #/[0-9][0-9,]*(?:\.[0-9]+)?(?![0-9,.]*\s*[천만]?\s*원)/#).map { $0.output.replacingOccurrences(of: ",", with: "") } }
        let used = Set(numbers(page))
        return info.featureLines.filter { !numbers($0).allSatisfy(used.contains) }.map { "적어 주신 정보의 숫자가 페이지에 빠졌어요: \($0)" }
    }

    static func text(of copy: DetailCopy) -> String {
        ([copy.headline, copy.subheadline] + (copy.highlights ?? []) + copy.sections.flatMap { [$0.label, $0.title, $0.body] + $0.items }
            + copy.faqs.map { $0.question + " " + $0.answer } + copy.specs.map { $0.label + " " + $0.value }).joined(separator: "\n")
    }

    /// AI가 정한 구성을 쓸 수 있는 모양으로 다듬고, 바로 전 상품과 겹치면 바꾼다.
    static func tidy(_ copy: inout DetailCopy, photo: CGImage, recent: [String]) {
        let main = RGB.dominant(in: photo)
        if RGB(hex: copy.design.accent) == nil { copy.design.accent = main.hex }
        let accent = RGB(hex: copy.design.accent) ?? main
        // 노란 상품의 색을 진하게 만들면 탁한 갈색이 된다. 또렷한 대비색을 주인공으로 바꾸고, 상품 색은 환하게 살려 곁들인다.
        if let hue = accent.hue, 34..<80 ~= hue, accent.saturation > 0.85, accent.luminance < 0.3, let pop = RGB(hex: copy.design.pop), pop.contrast(.white) > 3 {
            let top = max(accent.r, accent.g, accent.b)
            (copy.design.accent, copy.design.pop) = (pop.hex, RGB(r: accent.r / top, g: accent.g / top, b: accent.b / top).mixed(.white, 0.12).hex)
        }
        if RGB(hex: copy.design.background) == nil { copy.design.background = "#FFFFFF" }
        if RGB(hex: copy.design.surface) == nil { copy.design.surface = accent.mixed(.white, 0.88).hex }
        if RGB(hex: copy.design.pop) == nil { copy.design.pop = accent.mixed(.white, 0.65).hex }
        // 바탕이 짙으면 글이 묻히고 어수선해 보인다. 넓은 바탕은 흰색에 가깝게 맞춘다.
        func light(_ hex: String, _ least: Double) -> String {
            var c = RGB(hex: hex) ?? .white
            while c.luminance < least { c = c.mixed(.white, 0.25) }
            return c.hex
        }
        copy.design.background = light(copy.design.background, 0.9)
        copy.design.surface = light(copy.design.surface, 0.76)
        if let a = RGB(hex: copy.design.background), let b = RGB(hex: copy.design.surface), a.contrast(b) < 1.04 { copy.design.surface = light(accent.mixed(.white, 0.9).hex, 0.76) }
        let heroes = DetailPage.heroLayouts
        if !heroes.contains(copy.design.hero) { copy.design.hero = "poster" }
        if let last = recent.last, last.contains("첫 화면 \(copy.design.hero),"), let i = heroes.firstIndex(of: copy.design.hero) {
            copy.design.hero = heroes[(i + 2) % heroes.count]
        }
        if copy.heroScene.trimmed.isEmpty { copy.heroScene = plainScene }
        // 지니지 않는 상품에 사람을 그리면 손과 얼굴이 어색해 거의 버려지므로 장면에서 사람을 뺀다.
        if let wear = copy.wear, wear.trimmed.isEmpty {
            copy.sections.removeAll { $0.layout == "worn" }
            copy.heroScene = withoutPeople(copy.heroScene)
            for i in copy.sections.indices { copy.sections[i].scenes = copy.sections[i].scenes.map(withoutPeople) }
        }

        var before = copy.design.hero, once = Set<String>()
        copy.highlights?.removeAll(where: showsGap)
        copy.specs.removeAll { showsGap($0.value) }
        // 빠진 정보만 말하는 구역은 이미지를 그리기 전에 뺀다.
        copy.sections.removeAll { showsGap($0.title) || (!$0.body.trimmed.isEmpty && withoutGaps($0.body).isEmpty) }
        copy.sections = copy.sections.map { section in
            var s = section
            s.body = withoutGaps(s.body)
            s.items = s.items.map(\.trimmed).filter { !$0.isEmpty && (!showsGap($0) || DetailPage.photoLists.contains(s.layout)) }
            // 장면과 사진 번호의 짝을 지키며 빈 자리를 뺀다.
            let slots = s.scenes.indices.map { n in (scene: s.scenes[n].trimmed, photo: s.photos.map { $0.indices.contains(n) ? $0[n] : 0 } ?? 0, spot: s.spots.flatMap { $0.indices.contains(n) ? $0[n] : nil }) }.filter { !$0.scene.isEmpty || $0.photo > 0 }
            s.scenes = slots.map { $0.photo > 0 ? PhotoUse.registered : $0.scene }
            s.photos = slots.map(\.photo)
            s.spots = s.spots == nil ? nil : slots.map { $0.spot ?? .init(photo: 0, x: 0, y: 0, width: 0, height: 0) }
            // 영어 장면 설명이 사진 설명 자리에 섞이면 뺀다.
            if s.items.contains(where: { $0.range(of: "[A-Za-z]{3,} [A-Za-z]+ [A-Za-z]+", options: .regularExpression) != nil }) { s.items = [] }
            if s.layout == "point" { s.label = "" }
            if !DetailPage.layouts.contains(s.layout) { s.layout = s.scenes.isEmpty ? "statement" : "frame" }
            if s.layout == "compare" { s.items.removeAll { $0.split(separator: ">").count != 2 } }
            // 큰 숫자 자리에 숫자가 없으면 카드로 보여 준다.
            if s.layout == "number", !s.items.allSatisfy({ $0.contains(":") && $0.contains(#/[0-9]/#) }) { s.layout = "cards" }
            // 눈에 띄는 구성은 한 번만 써야 힘이 있다.
            if ["compare", "number", "stickers", "bubbles"].contains(s.layout), !once.insert(s.layout).inserted { s.layout = s.layout == "compare" ? "statement" : "cards" }
            if s.layout == "statement", s.items.contains(where: { $0.contains(">") }) { s.items = [] }
            if DetailPage.itemLayouts.contains(s.layout), s.items.count < 2 { s.layout = "statement" }
            if ["scenes", "gallery", "detail", "process"].contains(s.layout), s.scenes.count < 2 { s.layout = "frame" }
            if s.layout == "size", s.items.isEmpty { s.layout = "frame" }
            // 두 칸씩 놓으므로 홀수면 빈칸이 생긴다.
            if s.layout == "gallery", s.scenes.count % 2 == 1 { s.scenes.removeLast() }
            if DetailPage.imageLayouts[s.layout] != nil {
                if s.scenes.isEmpty { s.scenes = [plainScene] }
                if !DetailPage.photoLists.contains(s.layout) { s.scenes = Array(s.scenes.prefix(1)) }
                // 이웃한 구역이 같은 모양이면 바꾼다.
                if s.layout == before, !(DetailPage.photoLists + ["point", "size"]).contains(s.layout) { s.layout = ["split", "overlap", "slant", "frame"].first { $0 != before } ?? "frame" }
            } else { s.scenes = [] }
            before = s.layout
            return s
        }
    }

    /// 영어 장면 설명에서 사람이 나오는 구절만 뺀다.
    private static func withoutPeople(_ scene: String) -> String {
        let person = #/(?i)\b(person|people|adult|woman|man|someone|hands?|fingers?|arms?|wearer|worn|wearing|sleeping)\b/#
        guard scene.contains(person) else { return scene }
        let rest = scene.split(whereSeparator: { ",.".contains($0) }).map { String($0).trimmed }.filter { !$0.isEmpty && !$0.contains(person) }
        let text = rest.joined(separator: ", ")
        return text.contains(#/(?i)same/#) ? text + "." : "The same product in a bright, tidy room" + (text.isEmpty ? "." : ", \(text).")
    }
}
