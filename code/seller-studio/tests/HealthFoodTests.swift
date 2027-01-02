import Foundation

/// 상품명만 적어도 건강식품 광고 규정을 지키는지.
func healthFoodTests() {
    func food(_ name: String, _ features: String = "") -> HealthFood? { HealthFood(ProductInfo(name: name, features: features)) }
    check("상품명에 성분만 있어도 살핀다", ["Ownist 트리플콜라겐 오렌지", "아임비타 멀티비타민", "글루타치온 화이트", "Triple Collagen"].allSatisfy { food($0)?.kind == .unknown })
    check("상품명만 적어도 효능을 말하는 문구를 찾는다", food("트리플콜라겐 오렌지").map { !$0.banned(in: "먹고 나서 관절염이 나았어요").isEmpty && !$0.loose(in: "피부 탄력이 살아나요").isEmpty && $0.withoutBanned("오렌지 맛이에요. 변비 치료에 좋아요.") == "오렌지 맛이에요." } == true)
    check("일반식품이라고 적으면 일반식품으로 본다", food("트리플콜라겐 오렌지", "일반식품").map { $0.kind == .general && !$0.banned(in: "콜라겐 영양제").isEmpty } == true)
    check("상품명을 적지 않으면 AI가 지은 이름으로 본다", HealthFood(ProductInfo(), name: "콜라겐 스틱") != nil && HealthFood(ProductInfo(name: "머그컵"), name: "콜라겐 스틱") == nil)
    check("바르거나 쓰는 물건은 식품으로 보지 않는다", ["콜라겐 크림", "콜라겐 마스크팩", "비타민C 토너", "히알루론산 앰플", "Collagen Cream", "비타민 샤워 필터", "아연 건전지", "비타민 보관함", "강아지 칼슘", "머그컵"].allSatisfy { food($0) == nil } && food("콜라겐 탄력", "얼굴에 바르는 화장품") == nil)
}
