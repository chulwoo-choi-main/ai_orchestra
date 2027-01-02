import CoreGraphics
import Foundation

/// AI가 정한 구성을 쓸 수 있는 모양으로 다듬고, 바로 전 상품과 겹치면 바꾼다.
extension CopyWriter {
    static func tidy(_ copy: inout DetailCopy, photo: CGImage, recent: [String]) {
        tidyColors(&copy, main: RGB.dominant(in: photo))
        tidyHero(&copy, recent: recent)
        copy.highlights?.removeAll(where: showsGap)
        copy.specs.removeAll { showsGap($0.value) }
        // 빠진 정보만 말하는 구역은 이미지를 그리기 전에 뺀다.
        copy.sections.removeAll { showsGap($0.title) || (!$0.body.trimmed.isEmpty && withoutGaps($0.body).isEmpty) }
        var before = copy.design.hero, once = Set<String>()
        for i in copy.sections.indices {
            var section = filled(copy.sections[i])
            chooseLayout(&section, once: &once)
            fit(&section, to: copy.design)
            choosePictures(&section, before: before)
            copy.sections[i] = section
            before = section.layout
        }
    }

    // MARK: 색과 첫 화면

    private static func tidyColors(_ copy: inout DetailCopy, main: RGB) {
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
    }

    private static func tidyHero(_ copy: inout DetailCopy, recent: [String]) {
        // 오려 낸 상품이 없으면 그것으로 꾸미는 첫 화면을 쓸 수 없다.
        let heroes = (DetailFormat.named(copy.design.format)?.heroes ?? DetailPage.heroLayouts).filter { $0 != "stage" || copy.design.cut != nil }
        if !heroes.contains(copy.design.hero) { copy.design.hero = heroes.randomElement() ?? "poster" }
        if let last = recent.last, last.contains("첫 화면 \(copy.design.hero),"), let i = heroes.firstIndex(of: copy.design.hero) {
            copy.design.hero = heroes[(i + 1) % heroes.count]
        }
        if copy.heroScene.trimmed.isEmpty { copy.heroScene = plainScene }
        // 지니지 않는 상품에 사람을 그리면 손과 얼굴이 어색해 거의 버려지므로 장면에서 사람을 뺀다.
        if let wear = copy.wear, wear.trimmed.isEmpty {
            copy.sections.removeAll { $0.layout == "worn" }
            copy.heroScene = withoutPeople(copy.heroScene)
            for i in copy.sections.indices { copy.sections[i].scenes = copy.sections[i].scenes.map(withoutPeople) }
        }
    }

    // MARK: 구역

    /// 빈 항목과 빈 사진 자리를 뺀다.
    private static func filled(_ section: DetailCopy.Section) -> DetailCopy.Section {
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
        return s
    }

    /// 내용에 맞지 않는 구성을 바꾼다. `once`는 이미 쓴 눈에 띄는 구성이다.
    private static func chooseLayout(_ s: inout DetailCopy.Section, once: inout Set<String>) {
        if s.layout == "point" { s.label = "" }
        if !DetailPage.layouts.contains(s.layout) { s.layout = s.scenes.isEmpty ? "statement" : "frame" }
        if s.layout == "compare" { s.items.removeAll { $0.split(separator: ">").count != 2 } }
        // 큰 숫자 자리에 숫자가 없으면 카드로 보여 준다.
        if s.layout == "number", !s.items.allSatisfy({ $0.contains(":") && $0.contains(#/[0-9]/#) }) { s.layout = "cards" }
        // 막대는 모두 비율일 때만 길이를 견줄 수 있다.
        if s.layout == "meter", s.items.count < 2 || !s.items.allSatisfy({ $0.contains(":") && DetailSections.percent($0) != nil }) { s.layout = "cards" }
        if s.layout == "spotlight", s.items.isEmpty { s.layout = "statement" }
        if s.layout == "tiles", s.items.count < 2 { s.layout = "frame" }
        // 눈에 띄는 구성은 한 번만 써야 힘이 있다.
        if ["compare", "number", "stickers", "bubbles", "meter", "around", "tiles", "reasons"].contains(s.layout), !once.insert(s.layout).inserted { s.layout = s.layout == "compare" ? "statement" : s.layout == "tiles" ? "frame" : "cards" }
        if s.layout == "statement", s.items.contains(where: { $0.contains(">") }) { s.items = [] }
        if DetailPage.itemLayouts.contains(s.layout), s.layout != "spotlight", s.items.count < 2 { s.layout = "statement" }
        if ["scenes", "gallery", "detail", "process"].contains(s.layout), s.scenes.count < 2 { s.layout = "frame" }
        if s.layout == "size", s.items.isEmpty { s.layout = "frame" }
        // 두 칸씩 놓으므로 홀수면 빈칸이 생긴다.
        if s.layout == "gallery", s.scenes.count % 2 == 1 { s.scenes.removeLast() }
    }

    /// 양식과 맞지 않는 구성을 비슷한 일을 하는 구성으로 바꾼다.
    private static func fit(_ s: inout DetailCopy.Section, to design: DetailCopy.Design) {
        if s.layout == "around", design.cut == nil { s.layout = "reasons" }
        guard let format = DetailFormat.named(design.format), format.avoid.contains(s.layout) else { return }
        s.layout = ["table": "reasons", "compare": "reasons", "bubbles": "statement", "stickers": "cards", "checks": "reasons"][s.layout] ?? "frame"
        if s.layout == "reasons", s.items.contains(where: { $0.contains(">") }) { s.items = s.items.map { $0.split(separator: ">").map { String($0).trimmed }.joined(separator: ": ") } }
        if s.layout == "statement" { s.items = Array(s.items.prefix(3)) }
    }

    /// 구성에 맞게 이미지 수를 맞춘다. `before`는 바로 앞 구역의 구성이다.
    private static func choosePictures(_ s: inout DetailCopy.Section, before: String) {
        if DetailPage.imageLayouts[s.layout] != nil {
            if s.scenes.isEmpty { s.scenes = [plainScene] }
            if !DetailPage.photoLists.contains(s.layout) { s.scenes = Array(s.scenes.prefix(1)) }
            // 이웃한 구역이 같은 모양이면 바꾼다.
            if s.layout == before, !(DetailPage.photoLists + ["point", "size"]).contains(s.layout) { s.layout = ["split", "overlap", "slant", "frame"].first { $0 != before } ?? "frame" }
        } else { s.scenes = [] }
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
