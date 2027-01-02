import CoreGraphics
import Foundation

/// 구역마다 함께 쓰는 제목, 본문, 사진의 HTML.
extension DetailSections {
    var accent: RGB { palette.accent }
    var pop: RGB { palette.pop }
    func esc(_ text: String) -> String { HTMLText.esc(text) }
    func rich(_ text: String) -> String { HTMLText.rich(text) }
    func source(_ image: CGImage) -> String { HTMLText.source(image) }

    /// 강조한 낱말이 없는 제목은 전체를 굵게 써서 훑어볼 때 눈에 걸리게 한다.
    func title(_ text: String, _ tag: String) -> String {
        text.trimmed.isEmpty ? "" : "<\(tag)\(text.contains("*") ? "" : " class=\"solid\"")>\(rich(text))</\(tag)>"
    }
    /// 본문의 첫 문장은 진하게 따로 놓는다. 그 줄만 읽어도 내용을 알 수 있다.
    func words(_ body: String) -> String {
        let text = body.trimmed
        if text.isEmpty { return "" }
        if let m = text.firstMatch(of: #/^([^.!?\n]{4,56}[.!?])\s+(\S[\s\S]*)$/#) { return "<p class=\"body\"><b>\(rich(String(m.output.1)))</b>\(rich(String(m.output.2)))</p>" }
        return "<p class=\"body\">\(rich(text))</p>"
    }
    func heading(_ label: String, _ text: String, _ body: String, hero: Bool) -> String {
        let inner = (label.trimmed.isEmpty ? "" : "<p class=\"label\">\(esc(label))</p>") + title(text, hero ? "h1" : "h2") + words(body)
        // 양식마다 제목과 글의 자리를 옮길 수 있게 묶는다.
        return format == nil || inner.isEmpty ? inner : "<header>\(inner)</header>"
    }
    /// "이름: 내용" 형식을 나눈다.
    func pair(_ item: String) -> (String, String)? {
        let parts = split(item)
        return parts.count == 2 && !parts[0].isEmpty && !parts[1].isEmpty ? (parts[0], parts[1]) : nil
    }
    func img(_ image: CGImage, _ ratio: CGFloat, exact: Bool = false, _ cls: String = "") -> String {
        let cut = image.productCropped(ratio)
        let shown = exact ? ratio : CGFloat(cut.width) / CGFloat(cut.height)
        return "<img class=\"\(cls)\" alt=\"\" style=\"aspect-ratio:\(String(format: "%.3f", shown))\" src=\"\(source(cut))\">"
    }

    /// 사진과 그 아래의 설명. 설명이 없으면 사진만 놓는다.
    func figure(_ image: String, _ items: [String], _ n: Int) -> String {
        "<figure>\(image)\(items.indices.contains(n) ? "<figcaption>\(rich(items[n]))</figcaption>" : "")</figure>"
    }
    /// "이름: 내용"을 많아야 둘로 나눈다. 비어 있으면 빈 목록이다.
    func split(_ item: String) -> [String] { item.split(separator: ":", maxSplits: 1).map { String($0).trimmed } }
}
