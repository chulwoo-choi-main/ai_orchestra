import AppKit

/// 제품 이미지 필터를 고르게 나누는지, 흰 배경이 다른 필터와 섞이지 않는지.
func filterTests() {
    let listed = ShootFilter.groups.flatMap(\.filters)
    check("모든 필터가 화면에 한 번씩 나온다", listed.count == Set(listed).count && Set(listed) == Set(ShootFilter.allCases))
    check("뺀 필터가 저장돼 있어도 남은 필터만 읽는다", ["실내", "호텔", "숲", "주방에서 무릎 짚기", "미니멀", "빈티지", "노을", "산행 중 먹기", "산책 중 먹기", "카페"].compactMap(ShootFilter.init) == [.cafe])

    check("흰 배경만 고르면 모두 흰 배경이다", ShootFilter.mixes([.white], count: 3).map(\.name) == ["흰 배경", "흰 배경", "흰 배경"])
    check("흰 배경은 사람, 분위기, 계절과 섞지 않는다", ShootFilter.mixes([.white, .cafe, .female, .dark, .winter], count: 4).map(\.name) == ["흰 배경", "겨울 어두운 40대 여성 카페", "흰 배경", "겨울 어두운 40대 여성 카페"])
    check("장소가 없어도 나머지 필터가 빠지지 않는다", ShootFilter.mixes([.white, .spring, .winter], count: 4).map(\.name) == ["흰 배경", "봄", "흰 배경", "겨울"])
    check("성별 없는 연령대는 흰 배경과 골라도 쓰지 않는다", ShootFilter.mixes([.white, .sixties], count: 2).allSatisfy(\.isWhite))

    let girl = ShootFilter.mixes([.infant, .female, .cafe], count: 1)[0], boy = ShootFilter.mixes([.infant, .male], count: 1)[0]
    check("영유아는 여자아이, 남자아이로 부른다", girl.name == "영유아 여자아이 카페" && boy.person?.name == "영유아 남자아이")
    check("영유아의 정해 둔 행동에는 알약과 배낭이 없다", [girl, boy].compactMap(\.person).flatMap { [$0.rest, $0.resting.act] }.allSatisfy { !ShootPerson.isUnfit(infant: $0) })
    check("영유아가 알약을 먹거나 목욕하는 행동은 거른다", ["wearing a top, one tiny pill between the fingertips", "wearing a swimsuit, swimming", "sitting and smiling"].allSatisfy(ShootPerson.isUnfit(infant:)))

    // 안내한 장수만큼 만들면 고른 필터가 모두 나오고, 한 장 모자라면 빠진다.
    var random = SystemRandomNumberGenerator(), wrong = 0
    for _ in 0..<3000 {
        let chosen = Set(ShootFilter.allCases.shuffled(using: &random).prefix(Int.random(in: 1...9))), used = ShootFilter.used(chosen), needed = ShootFilter.needed(chosen)
        func shown(_ count: Int) -> Set<ShootFilter> { Set(ShootFilter.mixes(chosen, count: count).flatMap { [$0.place, $0.mood, $0.season, $0.event, $0.sex, $0.age].compactMap { $0 } }) }
        if !shown(needed).isSuperset(of: used) || (needed > 1 && shown(needed - 1).isSuperset(of: used)) { wrong += 1 }
    }
    check("안내한 장수면 고른 필터가 모두 나온다(틀린 조합 \(wrong)개)", wrong == 0)

    // 거의 흰 배경 가운데에 상품이 있고, 상품 안에도 거의 흰 부분이 있다.
    let ctx = makeContext(100, 100)!
    for (gray, side) in [(250, 100), (100, 60), (250, 20)] as [(CGFloat, CGFloat)] {
        ctx.setFillColor(CGColor(srgbRed: gray / 255, green: gray / 255, blue: gray / 255, alpha: 1))
        ctx.fill(CGRect(x: 50 - side / 2, y: 50 - side / 2, width: side, height: side))
    }
    let before = ctx.makeImage()!, after = before.whitened()
    func level(_ image: CGImage, _ x: Int) -> Int { Int((NSBitmapImageRep(cgImage: image).colorAt(x: x, y: 50)!.redComponent * 255).rounded()) }
    check("거의 흰 배경을 밝힌다", level(after, 5) > level(before, 5) && level(after, 5) >= 253)
    check("상품과 상품 안의 흰 부분은 그대로 둔다", level(after, 30) == level(before, 30) && level(after, 50) == level(before, 50))

    // 순백 배경에 놓인 거의 흰 상품.
    ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
    ctx.setFillColor(CGColor(srgbRed: 0.97, green: 0.97, blue: 0.97, alpha: 1))
    ctx.fill(CGRect(x: 20, y: 20, width: 60, height: 60))
    let white = ctx.makeImage()!
    check("순백 배경에 놓인 흰 상품은 그대로 둔다", level(white.whitened(), 50) == level(white, 50))
}
