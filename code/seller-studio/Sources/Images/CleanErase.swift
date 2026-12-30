import CoreGraphics
import Foundation

/// 찾은 자리만 새로 그려 지우기.
extension PhotoCleaner {
    /// 지울 자리를 둘러싼 조각. 한 번에 여러 개를 시키면 빠뜨리므로 하나씩 나누고, 자리가 겹치는 것만 묶는다.
    private static func pieces(_ marks: [Mark], in photo: CGImage) -> [(rect: CGRect, marks: [Mark])] {
        let full = CGRect(x: 0, y: 0, width: photo.width, height: photo.height), least = min(max(full.width, full.height) * 0.4, 640)
        var groups = marks.map { [$0] }, i = 0
        while i < groups.count {
            if let j = groups.indices.first(where: { n in n > i && groups[n].contains { a in groups[i].contains { $0.box.intersects(a.box) } } }) {
                groups[i] += groups.remove(at: j)
                i = 0
            } else { i += 1 }
        }
        return groups.map { marks in
            // 비닐은 상품 전체에 걸쳐 있어 사진 전체를 본다.
            if marks.contains(where: \.wrap) { return (full, marks) }
            let box = marks.map { $0.place(in: photo) }.reduce(CGRect.null) { $0.union($1) }
            // 둘레를 함께 보여 주어야 배경이 이어진다. 너무 길쭉한 조각은 모델이 잘 그리지 못한다.
            var size = CGSize(width: max(least, box.width * 1.8), height: max(least, box.height * 1.8))
            size = CGSize(width: min(full.width, max(size.width, size.height * 0.6)), height: min(full.height, max(size.height, size.width * 0.6)))
            let x = min(max(0, box.midX - size.width / 2), full.width - size.width), y = min(max(0, box.midY - size.height / 2), full.height - size.height)
            return (CGRect(origin: CGPoint(x: x, y: y), size: size).integral.intersection(full), marks)
        }
    }

    /// 지우지 못한 사진은 nil이다.
    static func erase(_ work: [(photo: CGImage, marks: [Mark])]) async throws -> [CGImage?] {
        try await ImageEngine.open(photos: []) { painter in
            var numbers: [[(number: Int, rect: CGRect, marks: [Mark])]] = []
            for (photo, marks) in work {
                var list: [(number: Int, rect: CGRect, marks: [Mark])] = []
                for piece in pieces(marks, in: photo) {
                    guard let crop = photo.cropping(to: piece.rect) else { continue }
                    let boxes = piece.marks.map { mark in
                        let place = mark.place(in: photo), rect = piece.rect
                        return mark.wrap ? .unit
                            : CGRect(x: (place.minX - rect.minX) / rect.width, y: (place.minY - rect.minY) / rect.height, width: place.width / rect.width, height: place.height / rect.height)
                    }
                    let wrap = piece.marks.contains(where: \.wrap)
                    let keep = piece.marks.map(\.keep).filter { !$0.isEmpty }.joined(separator: "; ")
                    let prompt = """
                    Remove \(piece.marks.map(\.look).joined(separator: "; ")).\(wrap ? " The product is unwrapped and lies on the same plain surface.\(keep.isEmpty ? "" : " Keep \(keep), it is part of the product and clearly visible.")" : "") \
                    Keep everything else exactly the same: the same product, shape, face, markings, colors, position, size, camera angle, background and light.
                    """
                    list.append((try await painter.add(patch: crop, boxes: boxes, prompt: prompt), piece.rect, piece.marks))
                }
                numbers.append(list)
            }
            var made: [CGImage?] = []
            for (n, list) in numbers.enumerated() {
                let photo = work[n].photo
                guard !list.isEmpty, let ctx = makeContext(photo.width, photo.height) else { made.append(nil); continue }
                ctx.interpolationQuality = .high
                ctx.draw(photo, in: CGRect(x: 0, y: 0, width: photo.width, height: photo.height))
                var whole = true
                for (number, rect, marks) in list {
                    guard let patch = try await painter.image(number) else { whole = false; continue }
                    // 조각끼리 겹쳐도 다른 조각이 지운 자리를 되돌리지 않게, 지운 자리만 붙인다.
                    let soft = min(rect.width, rect.height) * 0.03
                    ctx.saveGState()
                    if !marks.contains(where: \.wrap) {
                        ctx.clip(to: marks.map { mark in
                            let place = mark.place(in: photo).insetBy(dx: -soft, dy: -soft)
                            return CGRect(x: place.minX, y: CGFloat(photo.height) - place.maxY, width: place.width, height: place.height)
                        })
                    }
                    ctx.draw(patch, in: CGRect(x: rect.minX, y: CGFloat(photo.height) - rect.maxY, width: rect.width, height: rect.height))
                    ctx.restoreGState()
                }
                made.append(whole ? ctx.makeImage() : nil)
            }
            return made
        }
    }
}
