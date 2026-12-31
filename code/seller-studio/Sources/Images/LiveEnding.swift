import CoreGraphics
import Foundation

/// "사람이 쓰는 영상"의 장면마다, 그린 시작 모습에서 동작을 마친 모습을 한 장 더 그린다. 동영상은 이 두 장 사이를 이어 움직인다.
extension ShotPainter {
    mutating func drawEnding(_ i: Int, from image: CGImage, in group: inout Group) async throws {
        guard let person = shots[i].person, person.uses, let end = shots[i].ending else { return }
        let printed = jobs[i].printed, prompt = """
        Edit the first image into the next moment of the same video, about three seconds later. The \(person.sex == .female ? "woman" : "man") is now \(end). \
        Everything else stays exactly the same: the same person, same face, same hair, same clothes, same place, same background, same light and same camera position. \
        A hand that does not take part in the movement stays in exactly the same place and pose as in the first image. \
        The product is exactly the same item with the same shape, size, color and markings. Natural anatomy, only two hands with five fingers each, only one person. Realistic photo.
        """
        let number = try await painter.add(ending: image, cover: printed?.cover(), job: jobs[i], prompt: prompt)
        group.addTask { [painter, turn = tries[i]] in .ended(i, turn: turn, try await painter.image(number)) }
    }
}
