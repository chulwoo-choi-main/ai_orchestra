import CoreGraphics

/// 새로 그리지 않고 자리를 채우는 방법.
extension ShotPainter {
    /// 미리 그려 둔 이미지를 이 자리에 쓴다. 정사각형이라 아주 길거나 넓은 자리에는 쓰지 않는다.
    mutating func useSpare(_ i: Int, in group: inout Group) -> Bool {
        guard !spares.isEmpty, shots[i].part == nil, shots[i].action == nil, !shots[i].captioned, (0.75...1.4).contains(shots[i].ratio) else { return false }
        let number = spares.removeFirst()
        used[i] = "미리 그려 둔 이미지"
        drawing += 1
        states[i] = .checking
        group.addTask { [color, painter] in .drawn(i, try await Self.finished(number, color: color, painter: painter)) }
        return true
    }

    /// 등록한 사진을 이 자리에 맞게 잘라 쓴다. 상품이 잘릴 자리거나 사진이 작으면 쓰지 않는다.
    mutating func useReal(_ i: Int) -> Bool {
        let shot = shots[i]
        // 사진 밑에 "카페에서"처럼 때와 장소를 적는 자리에 다른 사진을 넣으면 설명과 어긋난다.
        if shot.captioned || shot.solo { return false }
        if let part = shot.part?.cut(from: photos, ratio: shot.ratio) { result.images[shot.key] = part } else {
            guard shot.part == nil, let n = unused.first(where: { n in
                let rect = photos[n].productCrop(shot.ratio)
                return min(rect.width, rect.height) >= 400 && abs(rect.width / rect.height / shot.ratio - 1) < 0.15
            }), let image = photos[n].cropping(to: photos[n].productCrop(shot.ratio)) else { return false }
            unused.removeAll { $0 == n }
            result.images[shot.key] = image
        }
        result.real.insert(shot.key)
        states[i] = .done
        return true
    }

    /// 더 만들지 않을 자리. 첫 장면은 조금 다른 이미지라도 있으면 그것을 쓴다.
    mutating func drop(_ i: Int) {
        // 가까이 찍은 장면은 등록한 사진의 같은 부분이 상품 모습 그대로다.
        if result.images[shots[i].key] == nil, let real = shots[i].part?.cut(from: photos, ratio: shots[i].ratio) {
            result.images[shots[i].key] = real
            result.real.insert(shots[i].key)
            states[i] = .done
            return
        }
        states[i] = i == 0 && result.nearFirst != nil ? .done : .dropped
    }
}
