import CoreGraphics

/// 등록한 사진에서 가까이 보여 줄 부분. `box`는 왼쪽 위가 0, 오른쪽 아래가 1이다.
struct PhotoPart: Codable, Hashable, Sendable {
    var photo: Int; var box: CGRect

    /// 같은 가운데를 두고 더 가까이.
    var closer: PhotoPart { PhotoPart(photo: photo, box: box.insetBy(dx: box.width * 0.15, dy: box.height * 0.15)) }

    /// 등록한 사진에서 이 부분을 그대로 잘라 낸다. 늘리면 흐려질 만큼 작으면 nil.
    func cut(from photos: [CGImage], ratio: CGFloat) -> CGImage? {
        guard photos.indices.contains(photo) else { return nil }
        let image = photos[photo]
        var rect = box.place(in: image)
        if rect.width / rect.height > ratio { rect = rect.insetBy(dx: (rect.width - rect.height * ratio) / 2, dy: 0) } else { rect = rect.insetBy(dx: 0, dy: (rect.height - rect.width / ratio) / 2) }
        return min(rect.width, rect.height) >= 400 ? image.cropping(to: rect.integral) : nil
    }

    /// 이 부분을 가운데에 두고 정사각형으로 잘라 낸다. 부분이 작으면 흐려지지 않을 만큼 둘레를 넓힌다.
    func square(from photos: [CGImage]) -> CGImage? {
        guard photos.indices.contains(photo), box.width > 0, box.height > 0 else { return nil }
        let image = photos[photo], w = CGFloat(image.width), h = CGFloat(image.height), most = min(w, h)
        let side = min(most, max(max(box.width * w, box.height * h) * 1.12, 320, most * 0.3))
        // 거의 전체가 담기면 가까이 보는 뜻이 없다.
        guard side >= 240, side < most * 0.92 else { return nil }
        return image.cropping(to: CGRect(x: min(max(0, box.midX * w - side / 2), w - side), y: min(max(0, box.midY * h - side / 2), h - side), width: side, height: side).integral)
    }
}

/// 새로 만들 이미지 하나. `text`는 함께 보일 설명, `space`는 글자 자리를 위한 구도.
/// `solo`는 제품 이미지 만들기의 장면. 등록한 사진으로 대신하지 않고, 떨어지면 같은 장면을 다시 그린다. `dark`는 일부러 어둡게 찍는 장면.
/// `kept`는 사진 속 상품을 그대로 얹고 배경만 새로 그린 이미지.
/// `person`은 얼굴까지 보이게 넣을 사람.
/// `small`은 페이지에 작게 놓이는 이미지, `fixed`는 참고영상의 구도를 지켜야 하는 이미지.
struct Shot { let key: String; let scene: String; let text: String; let ratio: CGFloat; let space: String; var small = false; var fixed = false; var captioned = false; var part: PhotoPart?; var spot: PhotoPart?; var action: Action?; var solo = false; var dark = false; var kept = false; var person: ShootPerson?
    /// 동영상 장면에서 동작을 마친 모습(영어).
    var ending: String?
}

extension Shot {
    /// 사람이 나오면 안 되는 제품 이미지인지. 성별을 고르지 않았을 때다.
    var isEmpty: Bool { solo && person == nil }

    /// 이 맥에서 그릴 크기.
    var pixels: (Int, Int) {
        // 크기를 키우면 시간이 그만큼 늘어난다. 페이지에 작게 놓이는 사진은 작게 만든다.
        if solo { return (Settings.shootSize, Settings.shootSize) }
        // 동영상은 이보다 작게 만들어지므로, 두 장씩 그리는 장면은 작게 그려 시간을 줄인다.
        if ending != nil, ratio < 0.6 { return (512, 912) }
        if small { return ratio < 0.7 ? (512, 816) : ratio < 0.9 ? (560, 704) : (544, 544) }
        return ratio < 0.6 ? (640, 1136) : ratio < 0.7 ? (608, 912) : ratio < 0.9 ? (640, 800) : ratio > 1.1 ? (800, 640) : (704, 704)
    }
}

/// 상품을 실제로 쓰거나 먹는 모습.
enum Action: String, Codable, Sendable { case use, eat }
