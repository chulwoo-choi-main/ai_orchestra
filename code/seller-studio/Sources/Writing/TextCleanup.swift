import CoreGraphics
import Foundation

/// 숏폼과 상세페이지 문구를 함께 정리하는 도구.
extension CopyWriter {
    /// 장면을 정하지 못했거나 여러 번 실패했을 때 쓰는 단순한 장면.
    static let plainScene = "The same product as the clear hero of a bright, simple, tidy home scene in daylight, front three-quarter view"

    /// 어떤 문구인지 알려 주려고 붙인 "[제목]" 같은 말이 답에 따라오면 뗀다.
    static func clean(_ text: String) -> String { text.trimmed.replacing(#/^\[[^\]]{1,8}\]\s*/#, with: "") }

    /// "치수 정보는 없어요"처럼 빠진 정보를 구매자에게 말하는 문구인지. 이런 내용은 판매자가 볼 확인 목록에만 적는다.
    static func showsGap(_ text: String) -> Bool {
        text.contains(#/정보(에는|에|는|가)? ?(따로 )?(없|적혀|안내)|적혀 ?있지 않|안내(되어|돼) ?있지 않|(포함|가능|사용) 여부|판매자|판매 정보|자료에|확인되지 않|확인할 수 없/#)
    }

    /// 판매자가 "최대"라고 적지 않았으면 수치 앞의 "최대"를 뗀다. "가장 밝게 8시간"이 "최대 8시간"이 되면 뜻이 달라진다.
    static func withoutLimit(_ text: String, info: ProductInfo) -> String {
        info.allText.contains("최대") ? text : text.replacing(#/최대 (?=[0-9한두세네다여일열스])/#, with: "")
    }

    static func withoutGaps(_ text: String) -> String {
        guard showsGap(text) else { return text }
        return text.replacing(#/([.!?])\s+/#) { "\($0.output.1)\n" }.split(separator: "\n").map(String.init).filter { !showsGap($0) }.joined(separator: " ")
    }

    /// 한국어 문구에 가끔 섞여 나오는 일본어와 한자.
    static func hasForeign(_ text: String) -> Bool { text.contains(#/[\u{3040}-\u{30FF}\u{4E00}-\u{9FFF}]/#) }

    /// 두 번 고쳐도 남은 일본어와 한자는 지운다. 판매자가 적은 것은 그대로 둔다.
    static func withoutForeign(_ text: String, info: ProductInfo) -> String {
        hasForeign(text) && !hasForeign(info.allText) ? text.replacing(#/[\u{3040}-\u{30FF}\u{4E00}-\u{9FFF}]+/#, with: "").trimmed : text
    }
}
