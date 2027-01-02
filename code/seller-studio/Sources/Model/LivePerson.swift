import Foundation

/// "사람이 쓰는 영상"에 처음부터 끝까지 나오는 가상의 한 사람. `look`은 머리 모양과 옷(영어)이라, 장면이 바뀌어도 같은 사람으로 보이게 한다.
struct LivePerson: Codable {
    var sex: String, age: Int, look: String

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
}

extension ShortsCopy {
    var isLive: Bool { person != nil && scenes.contains(where: \.isLive) }
}
