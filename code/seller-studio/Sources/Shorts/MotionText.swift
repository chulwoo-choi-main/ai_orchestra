import Foundation

extension ShortsCopy.Scene {
    /// 사람이 상품을 쓰는 동작을 처음 모습부터 마친 모습까지 이어 움직이게 하는 말.
    func actionText(_ person: LivePerson?) -> String {
        let who = person?.sex == "male" ? "A man" : "A woman", motion = motions?.first?.trimmed ?? ""
        return "\(who) \(motion.isEmpty ? "moves naturally until \(end ?? "")" : motion). Natural smooth unhurried everyday movement. The face stays calm and natural. The head, both hands and the product stay fully inside the frame. The product keeps its exact shape, colors and markings. Static camera, realistic video, natural light."
    }

    /// 동영상 모델에 보낼 말. `steps`는 몇 번째 사진부터 몇 번째 사진까지인지다.
    /// 새 그림 대신 등록한 사진으로 채운 장면(`filled`)에는 그 그림에 맞춘 움직임을 쓰지 않는다. 사진에 없는 손이나 물건이 생긴다.
    /// 사람이나 손이 보이는 장면(`people`)은 손과 입을 크게 움직이면 일그러지므로, 자세를 지키고 숨 쉬듯 조금만 움직인다.
    /// `kept`는 사진 속 상품을 동영상 위에 그대로 얹을 장면이다.
    func motionText(_ steps: [Int], filled: Bool, people: Bool, kept: Bool) -> (text: String, holds: Bool) {
        if people, steps.count == 1 {
            // 상품을 얹는 장면의 사람은 먹지 않고 물잔만 들고 있다. 먹는다고 시키면 입을 벌려 말하는 것처럼 보인다.
            let life = does == .eat && !kept ? "The person holds the bite at the lips with a soft smile, blinks and breathes gently. Thin steam rises slowly." : "The person stays quiet with a relaxed calm face, closed mouth and the same faint smile, blinks and breathes gently. Soft light moves slowly in the background."
            return ("\(life) The hands keep the same grip and the same place, the fingers do not move. The product stays still and keeps its exact shape, colors and markings. Locked-off static camera. Realistic, calm, natural light.", true)
        }
        // 사진 속 상품을 위에 그대로 얹을 장면이라 카메라가 움직이면 어긋난다.
        if kept { return ("Soft light and gentle air move slowly in the background. The product and the surface stay completely still. Locked-off static camera. Realistic product commercial, natural light.", true) }
        let camera = switch guide?.move {
        case "in": "The camera slowly moves closer."
        case "out": "The camera slowly pulls back."
        case "left", "right", "up", "down": "The camera slowly glides \(guide!.move)."
        default: "The camera is almost still."
        }
        // 사람이 안 보이는 사진에 손의 움직임을 부탁하면 뭉개진 손이 생긴다.
        let hands = #"(?i)\b(hands?|fingers?|adult|person|people|man|woman|chopsticks|fork|spoon)\b"#
        let words = filled ? [] : steps.compactMap { n in (motions ?? []).indices.contains(n) ? motions![n].trimmed : nil }
            .filter { (text: String) -> Bool in !text.isEmpty && text.range(of: hands, options: String.CompareOptions.regularExpression) == nil }
        // 사진 한 장으로 만들 때 각도가 바뀌면 사진에 없던 옆면을 지어낸다. 위에서 찍은 파란 컵의 옆면이 흰색이 된 적이 있다.
        let angle = steps.count == 1 ? " The product is seen from exactly the same viewing angle the whole time, it never turns or tilts." : ""
        let action = words.isEmpty ? "Subtle natural movement of light and air around the product, the product itself stays still" : words.joined(separator: ". Then ")
        return ("\(action). \(camera)\(angle) The product keeps its exact shape, colors and markings. Realistic product commercial, natural light, smooth continuous motion.", words.isEmpty && steps.count == 1)
    }
}
