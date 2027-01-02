import Foundation

/// 적지 않은 섭취 횟수를 쓰지 않는지.
func dosageTests() {
    func dosage(_ features: String, name: String = "트리플콜라겐 오렌지") -> Dosage? { Dosage(ProductInfo(name: name, features: features)) }
    let none = dosage("")
    check("적지 않은 \"하루 한 번\"을 자막에서 뺀다", none?.withoutInvented("하루 한 번, *콜라겐* 시간") == "*콜라겐* 시간")
    check("강조 안에 있어도 뺀다", none?.withoutInvented("하루 *한 번* 챙겨요") == "챙겨요")
    check("조사가 붙으면 그 문장만 뺀다", none?.withoutInvented("오렌지 맛이에요. 하루 한 포면 충분해요. 스틱이라 편해요.") == "오렌지 맛이에요. 스틱이라 편해요.")
    check("\"1일 2회\"와 \"매일 두 알\"도 찾는다", ["1일 2회 드세요", "매일 두 알", "하루에 하나씩", "일일 일회"].allSatisfy { none?.invented(in: $0).count == 1 })
    check("횟수가 아닌 말은 그대로 둔다", ["하루 한 번째 줄", "하루 세 끼 사이", "매일 아침 식탁에서", "하루를 여는 시간", "하루 한 정도"].allSatisfy { none?.withoutInvented($0) == $0 })
    check("적은 횟수는 그대로 쓴다", ["1일 1회, 1회 1포를 물과 함께 섭취", "하루 한 번 한 포", "1일 섭취량 1포 (1일 1회)"].allSatisfy { dosage($0)?.invented(in: "하루 한 번, 하루 한 포, 하루 하나").isEmpty == true })
    check("적은 횟수와 다르면 뺀다", dosage("1일 2회, 1회 1정 섭취").map { $0.invented(in: "하루 한 번").count == 1 && $0.invented(in: "하루 한 알").count == 1 && $0.invented(in: "하루 두 번, 하루 두 알").isEmpty } == true)
    check("\"30포\"는 먹는 횟수가 아니다", dosage("2g x 30포")?.invented(in: "하루 한 포").count == 1)
    check("한 번 먹는 양은 지우지 않고 알린다", none?.unsure(in: "이때 한 포 하고 정해 두면 돼요") == ["한 포"] && none?.withoutInvented("한 포 꺼내 두면") == "한 포 꺼내 두면")
    check("먹지 않는 상품은 살피지 않는다", dosage("350ml", name: "머그컵") == nil && dosage("", name: "비타민 보관함") == nil)
}
