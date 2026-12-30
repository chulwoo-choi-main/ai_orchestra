import CoreGraphics
import Vision

extension CGImage {
    /// 사진에서 상품이 있는 곳을 찾아, 상품이 잘리지 않으면서 카드를 크게 채우는 영역을 고른다.
    func productCrop(_ preferred: CGFloat, closest: CGFloat = 0.6) -> CGRect {
        let w = CGFloat(width), h = CGFloat(height), full = CGRect(x: 0, y: 0, width: w, height: h)
        let request = VNGenerateObjectnessBasedSaliencyImageRequest()
        try? VNImageRequestHandler(cgImage: self).perform([request])
        let boxes = (request.results?.first?.salientObjects ?? []).map(\.boundingBox)
        // 상품을 찾지 못하면 사진 전체를 상품으로 본다.
        let found = boxes.reduce(CGRect.null) { $0.union($1) }
        let box = found.isNull || found.width < 0.05 || found.height < 0.05 ? full
            : CGRect(x: found.minX * w, y: (1 - found.maxY) * h, width: found.width * w, height: found.height * h)
        // 여백을 둔 상품 크기. 사진보다 커질 수는 없다.
        let need = CGSize(width: min(w, box.width * 1.2), height: min(h, box.height * 1.2))
        for step in 0...10 {
            let aspect = preferred + (w / h - preferred) * CGFloat(step) / 10
            let largest = w / h > aspect ? CGSize(width: h * aspect, height: h) : CGSize(width: w, height: w / aspect)
            guard largest.width >= need.width - 1, largest.height >= need.height - 1 else { continue }
            // 화질이 떨어지지 않게 정한 비율보다 작게 자르지는 않는다.
            let scale = min(1, max(closest, need.width / largest.width, need.height / largest.height))
            let size = CGSize(width: largest.width * scale, height: largest.height * scale)
            return CGRect(x: min(max(0, box.midX - size.width / 2), w - size.width), y: min(max(0, box.midY - size.height / 2), h - size.height),
                          width: size.width, height: size.height).integral.intersection(full)
        }
        return full
    }

    /// 상품이 잘리지 않게 이 비율에 맞춰 자른다. 자를 수 없으면 원본 그대로다.
    func productCropped(_ ratio: CGFloat, closest: CGFloat = 1) -> CGImage { cropping(to: productCrop(ratio, closest: closest)) ?? self }
}
