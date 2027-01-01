import CoreGraphics
import Foundation

/// 결과물에 쓰는 이미지. 등록한 실제 사진이거나 AI로 만든 연출 이미지.
struct Asset: Identifiable {
    let id: UUID
    let image: CGImage
    let staged: Bool
    /// 상품 사진으로 올린, AI로 만든 제품 이미지. 쓰는 방법은 등록한 사진과 같고 AI 안내만 붙는다.
    var isMade = false
    var isAI: Bool { staged || isMade }
    /// 사진 속 상품을 그대로 얹은 이미지에서 상품 자리만 흰 그림. 동영상으로 만들 때 상품의 글자를 지키는 데 쓴다.
    var matte: CGImage?
    /// 이미지 속 사람이 동작을 마친 모습. 있으면 동영상이 이 모습까지 움직인다.
    var ending: CGImage?
    init(id: UUID = UUID(), image: CGImage, staged: Bool, matte: CGImage? = nil, ending: CGImage? = nil) { self.id = id; self.image = image; self.staged = staged; self.matte = matte; self.ending = ending }
}
