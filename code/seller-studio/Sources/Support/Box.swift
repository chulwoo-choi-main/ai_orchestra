import CoreGraphics

extension CGRect {
    static let unit = CGRect(x: 0, y: 0, width: 1, height: 1)

    /// AI가 알려 준 자리(왼쪽 위가 0, 오른쪽 아래가 1000)를 0과 1 사이로 바꾼다.
    init(left: Int, top: Int, right: Int, bottom: Int) {
        self.init(x: Double(left) / 1000, y: Double(top) / 1000, width: Double(right - left) / 1000, height: Double(bottom - top) / 1000)
    }

    /// 0과 1 사이로 적은 자리를 이 사진의 픽셀 자리로 바꾼다.
    func place(in photo: CGImage) -> CGRect {
        let w = CGFloat(photo.width), h = CGFloat(photo.height)
        return CGRect(x: minX * w, y: minY * h, width: width * w, height: height * h)
    }
}
