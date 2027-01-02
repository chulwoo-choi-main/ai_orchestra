import Foundation

/// 필터 없이 특징으로 제품 이미지를 만들 때, 쓸 수 있는 장면만 고르게 고르는지.
func featureTests() {
    func scene(_ feature: Int, _ text: String = "The same box on a white table beside a halved orange, soft daylight") -> PhotoShoot.FeatureScene { .init(feature: feature, label: "맛\(feature)", cue: "오렌지", scene: text) }
    func usable(_ one: PhotoShoot.FeatureScene, food: Bool = false) -> Bool { PhotoShoot.isUsable(one, features: 3, isFood: food) }
    check("특징에 맞는 장면을 쓴다", usable(scene(1)) && usable(scene(3)))
    check("적지 않은 특징의 장면은 버린다", !usable(scene(0)) && !usable(scene(4)))
    check("사람이나 한글이 섞인 장면은 버린다", !usable(scene(1, "The same box held by a woman")) && !usable(scene(1, "The same box 식탁 위")))
    check("건강식품이면 병원 장면을 버린다", !usable(scene(1, "The same box on a hospital desk"), food: true))
    check("서로 다른 특징이 먼저 한 번씩 나온다", PhotoShoot.spread([1, 1, 2, 1, 3].map { scene($0) }, count: 4).map(\.feature) == [1, 2, 3, 1])
    check("건강식품은 효능을 말하는 특징을 빼고 나머지를 쓴다", PhotoShoot.showable(ProductInfo(name: "저분자 콜라겐 스틱", features: "관절염 치료\n상큼한 오렌지 맛")) == ["상큼한 오렌지 맛"])
    check("식품이 아니면 적은 특징을 모두 쓴다", PhotoShoot.showable(ProductInfo(name: "머그컵", features: "소재 세라믹\n\n용량 350ml")) == ["소재 세라믹", "용량 350ml"])
}
