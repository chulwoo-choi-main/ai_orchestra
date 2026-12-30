import Foundation

extension ShortsCopy.Scene {
    /// 동영상 모델에 보낼 말. `steps`는 몇 번째 사진부터 몇 번째 사진까지인지다.
    /// 새 그림 대신 등록한 사진으로 채운 장면(`filled`)에는 그 그림에 맞춘 움직임을 쓰지 않는다. 사진에 없는 손이나 물건이 생긴다.
    /// 사람이나 손이 보이는 장면(`people`)은 손과 입을 크게 움직이면 일그러지므로, 자세를 지키고 숨 쉬듯 조금만 움직인다.
    func motionText(_ steps: [Int], filled: Bool, people: Bool) -> (text: String, holds: Bool) {
        if people, steps.count == 1 {
            let life = does == .eat ? "The person holds the bite at the lips with a soft smile, blinks and breathes gently. Thin steam rises slowly." : "The person blinks and breathes gently, soft light moves slowly in the background."
            return ("\(life) The hands keep the same grip and the same place, the fingers do not move. The product stays still and keeps its exact shape, colors and markings. Locked-off static camera. Realistic, calm, natural light.", true)
        }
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
        let action = words.isEmpty ? "Subtle natural movement of light and air around the product, the product itself stays still" : words.joined(separator: ". Then ")
        return ("\(action). \(camera) The product keeps its exact shape, colors and markings. Realistic product commercial, natural light, smooth continuous motion.", words.isEmpty && steps.count == 1)
    }
}
