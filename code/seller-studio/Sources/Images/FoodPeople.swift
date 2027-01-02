/// 상자나 병에 담긴 영양 상품은 사진 속 모습 그대로 놓이므로 이미지마다 상자만 나온다.
/// 챙겨 먹는 순간을 말하는 자리 몇 곳에는 상품 뒤에 물잔을 든 평범한 어른을 함께 그린다.
extension Illustrator {
    static func withPeople(_ shots: [Shot]) -> [Shot] {
        // 첫 이미지, 위쪽에 자막이 놓여 얼굴을 가리는 자리, 상품이 끝에서 잘리는 동그란 자리, 글자를 가까이 보여 주는 자리, 치수 그림, 참고영상의 구도를 따르는 장면에는 넣지 않는다.
        let free = shots.indices.filter { i in
            let shot = shots[i]
            return i > 0 && shot.ratio >= 0.6 && !shot.fixed && shot.part == nil && shot.spot == nil && !shot.space.contains(#/pure white|Close detail|fills most|upper third|top edge|exactly centered/#)
        }
        // 먹는 장면, 여러 때를 보여 주는 장면, 나머지 순서로 고르고 서로 붙지 않게 한다.
        let order = free.filter { shots[$0].action != nil } + free.filter { shots[$0].action == nil && shots[$0].captioned } + free.filter { shots[$0].action == nil && !shots[$0].captioned && !shots[$0].small }
        var chosen: [Int] = []
        for i in order where chosen.count < 3 && !chosen.contains(where: { abs($0 - i) < 2 }) { chosen.append(i) }
        var shots = shots
        // 먹는 장면을 새로 그리면 상자의 글자가 깨지고 캡슐을 간식처럼 집어 먹는다. 상품은 모두 사진 그대로 놓는다.
        for i in shots.indices where shots[i].action == .eat { shots[i].action = nil }
        let people: [(ShootFilter, ShootFilter, String)] = [(.female, .forties, "a plain light knit top"), (.male, .fifties, "a plain navy shirt"), (.female, .sixties, "a plain cream cardigan")]
        for (n, i) in chosen.sorted().enumerated() {
            let (sex, age, top) = people[n]
            shots[i].person = ShootPerson(sex: sex, age: age, action: nil, act: "wearing \(top), smiling gently, holding one clear glass of water in one hand in front of the chest, the other hand resting on the table")
        }
        return shots
    }
}
