/// 제품 이미지에 나올 가상의 사람. 필터에서 고른 성별과 연령대, 상품에 맞는 행동을 담는다.
struct ShootPerson: Hashable, Sendable {
    let sex: ShootFilter, age: ShootFilter
    /// AI가 상품에 맞게 정한 행동(영어). 비어 있으면 `rest`를 쓴다.
    var act = ""
    /// 상품을 직접 들고 쓰는 동영상 장면인지. 다시 그려도 행동을 바꾸지 않는다.
    var uses = false

    /// "60대 여성", "영유아 여자아이"
    var name: String { "\(age.rawValue) \(isInfant ? (sex == .female ? "여자아이" : "남자아이") : sex.rawValue)" }
    /// 영유아는 만 3세쯤으로 그린다. 알약을 먹거나 혼자 산을 오르는 모습은 만들지 않는다.
    var isInfant: Bool { age == .infant }

    /// 이미지 모델에 보내는 말. 나이가 드러나는 얼굴과 머리도 적는다. 50대와 60대에 "older"나 "grey"를 앞세우면 80대처럼 그린다.
    var english: String {
        let woman = sex == .female, noun = woman ? "woman" : "man", her = woman ? "her" : "his"
        return switch age {
        case .infant: "a Korean toddler, a little \(woman ? "girl" : "boy") about 3 years old with a small toddler body, a round face with soft full cheeks and \(woman ? "soft black hair in two tiny pigtails" : "short soft black hair")"
        case .teens: "a Korean high school student, a \(woman ? "girl about 16" : "boy about 17") years old with a fresh youthful face without makeup and \(woman ? "straight black hair with bangs" : "short black hair")"
        case .twenties: "a Korean \(noun) in \(her) mid 20s with a smooth youthful face and black hair"
        case .thirties: "a Korean \(noun) in \(her) mid 30s with a healthy natural face and dark hair"
        case .forties: "a Korean \(noun) \(woman ? "about 40 years old with a natural healthy face" : "in his mid 40s with a mature healthy face") and black hair"
        case .fifties: "a Korean \(noun) about 50 years old with a mature healthy face, light smile lines and dark hair"
        case .sixties: "a healthy active Korean \(noun) about 60 years old with soft wrinkles and \(woman ? "short permed" : "short") dark hair with a little grey at the temples"
        case .seventies: "a Korean \(noun) in \(her) early 70s with wrinkles and short grey hair"
        default: "a very elderly Korean \(noun) in \(her) mid 80s with many deep wrinkles, age spots and thin white short hair"
        }
    }

    /// 상품을 몸에 메거나 입은 모습인지. 아니면 상품은 사람 앞에 놓인다.
    var isWearing: Bool { uses || act.contains(#/(?i)\b(product worn|carrying|shoulder|on the feet)\b/#) }

    /// 다시 그릴 때는 쉬운 행동으로 바꾼다. 먹지 않는 상품에 먹는 행동을 시키지 않게, 먹는 장면일 때만 바꾼다.
    var simpler: ShootPerson {
        if uses { return self }
        var person = self
        // 숟가락으로 먹던 음식은 다시 그려도 숟가락으로 먹는다. 손끝으로 먹이면 그릇에 없는 과자를 든다.
        if act.contains(#/(?i)spoon/#) {
            person.act = isInfant ? Self.infantMeal : "wearing a plain sweatshirt, sitting and eating from one small plain spoon held to the lips with one hand, the other hand out of view"
        } else if isEating || act.contains(#/(?i)\b(stick|sachet|pouch|packet|holding|glass)\b/#) { person.act = rest }
        return person
    }

    /// 상품을 사진 그대로 앞에 두고 그릴 때의 행동. 메거나 든 모습은 그릴 수 없다.
    var resting: ShootPerson {
        var person = self
        if isWearing || act.isEmpty { person.act = rest }
        return person
    }
    /// 상품 곁에서 쉬는 모습. 다시 그리거나 AI가 답하지 못했을 때 쓰는 가장 그리기 쉬운 행동이다.
    var rest: String { isInfant ? "wearing a plain long-sleeved cotton top and long pants, sitting upright and safely, relaxed with a natural gentle smile, looking at the product" : "wearing plain everyday clothes, relaxed with a natural gentle smile, looking at the product" }
    private static let infantMeal = "wearing a plain long-sleeved cotton top and long pants, sitting upright and safely, eating from one small plain round spoon held to the lips with one hand, the other hand out of view"

    /// 영유아에게 맞지 않는 행동인지. 알약과 작은 조각은 목에 걸릴 수 있고, 옷은 늘 다 갖춰 입는다.
    static func isUnfit(infant act: String) -> Bool {
        !act.lowercased().hasPrefix("wearing") || act.contains(#/(?i)\b(pills?|capsules?|tablets?|tiny|fingertips?|backpack|diapers?|nappy|bath|bathing|bathtub|swim\w*|shirtless|bare|naked|underwear|towel|climbing|standing on)\b/#)
    }

    private var isEating: Bool { Self.isEating(act) }
    static func isEating(_ act: String) -> Bool { act.contains(#/(?i)\b(mouth|lips|pill|capsule|bite|eating|spoon|teaspoon|sip|sipping|drinking)\b/#) }

    /// 표정. 적지 않으면 시무룩하게 그려진다. 먹는 입 모양은 바꾸지 않게 눈만 적는다.
    var mood: String {
        // 동영상에서 웃으라고 하면 눈을 찡그리거나 감는다.
        if uses { return ", with a relaxed calm face, eyes naturally open, lips gently closed in a faint natural smile" }
        if act.contains(#/(?i)\bsmil/#) { return "" }
        if isEating { return ", with bright cheerful eyes and lifted cheeks" }
        return act.isEmpty ? "" : ", with a bright pleasant face and a soft natural smile"
    }

    /// 검사할 때 알려 주는, 이미지에 꼭 보여야 할 모습.
    var shown: String { (isInfant ? "만 2~5세쯤으로 보이는 어린아이(학생이나 어른으로 보이면 안 됨)가 옷을 다 갖춰 입고 안전하게 있는 모습. " : "") + "상품을 쓰거나, 상품 곁에서 쉬거나, 바라보는 모습 가운데 하나. 상품이 앞에 있고 사람이 곁에 있으면 됨" }
}
