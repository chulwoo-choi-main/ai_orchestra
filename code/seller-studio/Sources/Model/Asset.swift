import CoreGraphics
import Foundation

/// 결과물에 쓰는 이미지. 등록한 실제 사진이거나 AI로 만든 연출 이미지.
struct Asset: Identifiable {
    let id: UUID
    let image: CGImage
    let staged: Bool
    init(id: UUID = UUID(), image: CGImage, staged: Bool) { self.id = id; self.image = image; self.staged = staged }
}
