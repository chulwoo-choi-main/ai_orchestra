import Foundation

/// "사람이 쓰는 영상"에 처음부터 끝까지 나오는 가상의 한 사람. `look`은 머리 모양과 옷(영어)이라, 장면이 바뀌어도 같은 사람으로 보이게 한다.
struct LivePerson: Codable {
    var sex: String, age: Int, look: String

    /// 이미지 모델과 동영상 모델이 모두 있어야 만들 수 있다.
    static var isReady: Bool { ImageEngine.isInstalled && Motion.isInstalled }

    /// 이 사람이 `act`를 하는 모습.
    func doing(_ act: String) -> ShootPerson {
        let ages: [ShootFilter] = [.twenties, .thirties, .forties, .fifties, .sixties, .seventies, .eighties]
        let clothes = look.trimmed.isEmpty ? "wearing plain everyday clothes" : look.trimmed
        return ShootPerson(sex: sex == "male" ? .male : .female, age: ages[min(max(age / 10 - 2, 0), ages.count - 1)], action: nil, act: "\(clothes), \(act)", uses: true)
    }
}

extension ShortsCopy.Scene {
    /// 사람이 동작을 시작하는 모습과 끝낸 모습이 모두 정해진 장면인지.
    var isLive: Bool { !shows && !(start ?? "").trimmed.isEmpty && !(end ?? "").trimmed.isEmpty }
    /// 상품을 한쪽 어깨에 멘 장면인지.
    var isOnShoulder: Bool { "\(visual) \(start ?? "")".contains(#/(?i)\b(on|over) (one|the|a|her|his) shoulder\b/#) }

    /// 한쪽 어깨에 멘 사람은 두 팔을 내린다. 끈을 잡으라고 하면 손이 반대쪽 빈 어깨로 가거나 셋이 된다.
    mutating func lowerArms() {
        func bare(_ text: String?) -> String {
            (text ?? "").replacing(#/(?i)(,| and| with| while)*\s*\b(the |her |his |one |both |other )+(hands?|arms?|elbows?)\b[^,.;]*/#) { _ in "" }.trimmed
        }
        start = "\(bare(start)), both arms hanging relaxed down along the body"
        end = "\(bare(end)), both arms still hanging relaxed"
        if motions?.first?.contains(#/(?i)\b(hands?|arms?|straps?|fingers?|adjust\w*|lifts?|pulls?|touch\w*)\b/#) ?? true { motions = ["breathes calmly and shifts the weight gently, the bag sways a little"] }
    }
}

extension ShortsCopy {
    var isLive: Bool { person != nil && scenes.contains(where: \.isLive) }

    /// 사람이 쓰는 장면의 자리를 잡는다. 얼굴과 상품과 움직임이 가리지 않게, 화면을 덮는 그늘 없이 글자만 아래에 붙인다.
    mutating func settleLive() {
        for i in scenes.indices where scenes[i].isLive {
            if scenes[i].does == nil { scenes[i].action = Action.use.rawValue }
            if scenes[i].guide == nil { scenes[i].layout = "sticker" }
            // 끈을 잡은 채 다른 손을 상품에 얹으라고 하면 상품이 둘로 갈라지거나 손이 셋이 된다. 다른 팔은 상품 뒤에 둔다.
            // 마친 모습에는 적지 않아야 그 팔이 처음 자리에 그대로 있다. 적으면 팔을 옮기느라 손이 번진다.
            if scenes[i].isOnShoulder { scenes[i].lowerArms(); continue }
            func calmArm(_ text: String?, _ rest: String) -> String? {
                guard let text, text.contains(#/(?i)\bon (one|the same|the) shoulder\b|\bstrap\b/#), !text.contains(#/(?i)\bboth hands\b/#) else { return text }
                return text.replacing(#/(?i)\b(the |her |his )?other (hand|arm)\b[^,.;]*/#) { _ in rest }
            }
            (scenes[i].start, scenes[i].end) = (calmArm(scenes[i].start, "the other arm behind the product"), calmArm(scenes[i].end, "the other arm unmoved"))
        }
    }

    /// 사람을 그리지 못한 장면은 멈춘 사진으로 채우지 않고 뺀다. 사람 장면이 셋보다 적게 남으면 그대로 둔다. 뺀 장면의 수를 돌려준다.
    mutating func dropStill(_ images: inout [String: Asset]) -> Int {
        let bad = scenes.indices.filter { scenes[$0].isLive && images[Self.key($0)]?.staged != true }, live = scenes.filter(\.isLive).count
        guard !follows, !bad.isEmpty, live - bad.count >= 3 else { return 0 }
        keep(scenes.indices.filter { !bad.contains($0) }, &images)
        return bad.count
    }

    /// 겉에 글자가 인쇄된 상품은 사진 그대로 앞에 놓이므로, 사람은 상품을 만지지 않고 뒤에서 움직인다. 화면이 상품과 사람으로 차서 글자는 색면에 따로 둔다.
    mutating func standBehind(food: Bool) {
        var n = 0
        for i in scenes.indices where scenes[i].isLive {
            let acts = [scenes[i].start, scenes[i].end, scenes[i].motions?.first].compactMap(\.self).joined(separator: ". ")
            let allowed = food ? acts.contains(#/(?i)\b(glass|mug|cup)\b/#) && !acts.contains(#/(?i)\b(pills?|capsules?|tablets?|sticks?|sachets?|powder)\b/#) : true
            // 잔을 내려놓는 동작은 잔이 녹듯 사라진다.
            if !allowed || acts.contains(#/(?i)\b(set|sets|setting|put|puts|lowers?|lowering|resting|placed?|places) [^.,]{0,20}\b(glass|mug|cup)\b|\b(glass|mug|cup) (resting|set|down|placed)\b/#) || Self.touches(acts) || HealthFood.isPosing(act: acts) {
                let safe = Self.behind[n % Self.behind.count]
                (scenes[i].start, scenes[i].end, scenes[i].motions) = (safe.start, safe.end, [safe.motion])
            }
            if food {
                scenes[i].action = Action.use.rawValue
                // 색을 적지 않으면 저녁 장면의 물을 와인처럼 붉게 그린다.
                func water(_ text: String?) -> String? { text?.replacing(#/(?i)\b(clear |plain |simple |one |half-full )*(water glass|glass of water|drinking glass|glass)\b/#) { _ in "clear glass of plain colorless water" } }
                (scenes[i].start, scenes[i].end, scenes[i].motions) = (water(scenes[i].start), water(scenes[i].end), scenes[i].motions?.compactMap(water))
            }
            if scenes[i].guide == nil { scenes[i].layout = n % 2 == 0 ? "split" : "card" }
            n += 1
        }
    }

    private static func touches(_ acts: String) -> Bool {
        acts.contains(#/(?i)\b(hold|pick|lift|open|pour|squeez|appl|tak|grab|reach|touch|put|rais|tear|shak)\w*\b[^.,]{0,40}\b(product|package|packet|box|carton|bottle|pouch|bag|jar|tube|can|container|same)\b/#)
    }
    private static let behind = [
        (start: "sitting with both hands resting on the table and a soft closed-mouth smile", end: "drinking water from one clear glass held in one hand, the rim touching the lips", motion: "picks up a clear glass of water and calmly drinks from it"),
        (start: "sitting upright and looking down at the product, both hands resting on the table", end: "leaning a little closer to the product with a gentle closed-mouth smile, both hands still resting on the table", motion: "slowly leans a little closer to the product and smiles gently"),
        (start: "sitting and looking at the product, both hands resting on the table", end: "holding one plain white mug with both hands just below the chin with a soft closed-mouth smile", motion: "slowly raises a plain white mug with both hands and smiles softly"),
    ]
}
