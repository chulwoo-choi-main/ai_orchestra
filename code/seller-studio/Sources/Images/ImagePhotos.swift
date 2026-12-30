import CoreGraphics
import Vision

/// 모델에 넣을 사진과 모델이 그린 이미지 자르기.
extension ImageEngine {
    /// 상품 하나의 자리를 조금 넉넉하게 잘라 낸다. `box`는 왼쪽 위가 0, 오른쪽 아래가 1이다.
    static func crop(_ photo: CGImage, to box: CGRect) -> CGImage? {
        let w = CGFloat(photo.width), h = CGFloat(photo.height), pad = max(box.width * w, box.height * h) * 0.05
        return photo.cropping(to: box.place(in: photo).insetBy(dx: -pad, dy: -pad)
            .intersection(CGRect(x: 0, y: 0, width: w, height: h)).integral)
    }

    /// 그 자리에 정말 물건이 있는지 맥의 배경 분리 기능으로 본다. 판단할 수 없으면 있다고 본다.
    static func holdsProduct(_ photo: CGImage, _ box: CGRect) -> Bool {
        let request = VNGenerateForegroundInstanceMaskRequest(), handler = VNImageRequestHandler(cgImage: photo)
        guard (try? handler.perform([request])) != nil, let found = request.results?.first,
              let mask = try? found.generateScaledMaskForImage(forInstances: found.allInstances, from: handler) else { return true }
        CVPixelBufferLockBaseAddress(mask, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(mask, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(mask) else { return true }
        let w = CVPixelBufferGetWidth(mask), h = CVPixelBufferGetHeight(mask), row = CVPixelBufferGetBytesPerRow(mask)
        var hits = 0
        for y in 0..<20 {
            for x in 0..<20 {
                let px = min(w - 1, Int((box.minX + box.width * (CGFloat(x) + 0.5) / 20) * CGFloat(w))), py = min(h - 1, Int((box.minY + box.height * (CGFloat(y) + 0.5) / 20) * CGFloat(h)))
                if base.advanced(by: py * row).assumingMemoryBound(to: Float.self)[px] > 0.5 { hits += 1 }
            }
        }
        return hits >= 120
    }

    /// 사람이 나오는 장면은 조금 길게 그린 뒤 위를 잘라, 입과 턱이 화면에 남지 않게 한다. 어깨와 상품이 잘릴 자리면 위를 덜 자르고 아래를 자른다.
    static func headless(_ image: CGImage, spare: Int) -> CGImage {
        guard spare > 0, image.height > spare * 3 else { return image }
        let request = VNDetectHumanBodyPoseRequest(), h = CGFloat(image.height), w = CGFloat(image.width)
        try? VNImageRequestHandler(cgImage: image).perform([request])
        var top = CGFloat(spare)
        // 가장 큰 사람의 두 어깨에서 턱 아래 높이를 짐작한다.
        let bodies = (request.results ?? []).compactMap { body -> (neck: CGFloat, width: CGFloat)? in
            guard let l = try? body.recognizedPoint(.leftShoulder), let r = try? body.recognizedPoint(.rightShoulder), min(l.confidence, r.confidence) > 0.3 else { return nil }
            return ((1 - max(l.location.y, r.location.y)) * h, abs(l.location.x - r.location.x) * w)
        }
        if let body = bodies.max(by: { $0.width < $1.width }), body.width > w * 0.15 { top = min(top, max(0, body.neck - body.width * 0.2)) }
        return image.cropping(to: CGRect(x: 0, y: top.rounded(), width: w, height: h - CGFloat(spare))) ?? image
    }
}
