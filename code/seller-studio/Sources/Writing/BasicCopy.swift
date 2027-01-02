import CoreGraphics
import Foundation

/// AI를 쓸 수 없을 때의 기본 문구.
extension CopyWriter {
    // MARK: AI 없이 만들기

    static func basicShorts(photos: [CGImage], info given: ProductInfo) throws -> ShortsCopy {
        let info = HealthFood.safe(given), name = try basicName(info), food = HealthFood(given)
        var lines = [(name, "\(name), 지금 만나 보세요.")]
        // 기능성 문구는 줄이면 안 되고 자막에는 길어서, 올릴 글에만 넣는다.
        lines += info.featureLines.filter { food?.functions.contains($0) != true }.prefix(4).map { ($0, $0) }
        while lines.count < min(4, max(3, photos.count)) {
            lines.append(lines.count == 1 ? ("첫눈에 반하는 순간", "보자마자 마음이 가는 데는 이유가 있어요.") : ("가까이 볼수록", "가까이서 볼수록 더 마음에 들 거예요."))
        }
        lines.append(("지금, 만나 보세요", "자세한 이야기는 상품 페이지에서 만나 보세요."))
        let shape = Shape(name), accent = RGB.dominant(in: photos[0])
        let looks = ["split", "card", "type", "bottom", "circle", "full"]
        var copy = ShortsCopy(
            productName: name, design: .init(concept: "", background: accent.mixed(.white, 0.9).hex, accent: accent.hex, pop: accent.mixed(.white, 0.62).hex, type: shape.pick(["impact", "friendly", "modern"], 3), shape: shape.pick(["soft", "round", "sharp"], 7), motion: shape.pick(["bold", "playful", "smooth"], 5)),
            scenes: lines.enumerated().map { .init(layout: $0.offset == lines.count - 1 ? "card" : looks[(shape.seed + $0.offset) % looks.count], label: "", caption: $0.element.0, narration: $0.element.1, visual: "") },
            youtubeTitle: name, youtubeDescription: (["\(name) 소개 영상입니다."] + info.featureLines).joined(separator: "\n"),
            instagramCaption: ([name] + info.featureLines).joined(separator: "\n"),
            hashtags: [name, "상품추천", "쇼핑"], checkItems: missingInfo(info))
        PhotoUse.complete(&copy, count: photos.count)
        if food?.kind == .functional { copy.addDisclaimer() }
        copy.checkItems = (food?.notes(for: text(of: copy)) ?? []) + copy.checkItems
        return copy
    }

    static func basicDetail(photos: [CGImage], info given: ProductInfo) throws -> DetailCopy {
        let info = HealthFood.safe(given), name = try basicName(info), food = HealthFood(given)
        let accent = RGB.dominant(in: photos[0]), features = info.featureLines
        let shape = Shape(name)
        var sections: [DetailCopy.Section] = []
        if features.count > 1 {
            sections.append(.init(layout: shape.pick(["cards", "checks"], 1), label: "", title: "한눈에 보는 *특징*", body: "", items: Array(features.prefix(4)), scenes: []))
        }
        // 첫 화면에 한 장을 쓰므로 남은 사진 수만큼만 만든다. 사진 없이 제목만 있는 구역은 비어 보인다.
        for (i, feature) in features.prefix(min(3, photos.count - 1)).enumerated() {
            sections.append(.init(layout: "point", label: "", title: feature, body: "", items: [], scenes: [PhotoUse.registered], photos: [i + 2]))
        }
        var copy = DetailCopy(
            productName: name, headline: name, subheadline: "", heroScene: name,
            design: .init(concept: "", background: "#FFFFFF", surface: accent.mixed(.white, 0.9).hex, accent: accent.hex, pop: accent.mixed(.white, 0.62).hex,
                          type: shape.pick(["impact", "friendly", "modern"], 3), shape: shape.pick(["soft", "round", "sharp"], 7), hero: shape.pick(heroes(for: photos[0]), 5)),
            sections: sections, faqs: [], specs: features.dropFirst(features.count > 1 ? 4 : 0).map { .init(label: "특징", value: $0) }, checkItems: missingInfo(info))
        PhotoUse.complete(&copy, count: photos.count)
        let text = text(of: copy)
        if let food { copy.specs = food.complete(copy.specs) }
        copy.checkItems = (food?.notes(for: text) ?? []) + copy.checkItems
        return copy
    }

    /// AI 없이는 사진만 보고 이름을 알 수 없다. 지어낸 이름으로 만들지 않는다.
    private static func basicName(_ info: ProductInfo) throws -> String {
        let name = info.name.trimmed
        guard !name.isEmpty else { throw AppError("AI 없이 만들려면 왼쪽에 상품명을 적어 주세요.") }
        return name
    }

    /// 첫 화면의 구성 가운데 이 사진의 상품이나 사람이 잘리지 않는 것. 나눈 화면(split)은 세로로 긴 사진에만, 동그란 틀은 안에 다 들어가는 사진에만 쓴다.
    static func heroes(for photo: CGImage) -> [String] {
        DetailPage.heroLayouts.filter { layout in
            switch layout {
            case "split": CGFloat(photo.width) / CGFloat(photo.height) <= 0.5
            case "circle": photo.productCropped(1).fitsCircle
            default: true
            }
        }
    }

    /// 이름에 따라 모양을 정해 상품마다 다르게 보이게 한다.
    private struct Shape {
        let seed: Int
        init(_ name: String) { seed = name.unicodeScalars.reduce(0) { ($0 * 31 + Int($1.value)) % 9973 } }
        func pick(_ list: [String], _ step: Int) -> String { list[(seed / step) % list.count] }
    }

    private static func missingInfo(_ info: ProductInfo) -> [String] {
        var items = ["AI 없이 만든 기본 문구예요. 문구를 고쳐서 다시 만들어 보세요."]
        if info.featureLines.isEmpty { items.append("특징을 한 줄에 하나씩 적어 주세요.") }
        return items
    }
}
