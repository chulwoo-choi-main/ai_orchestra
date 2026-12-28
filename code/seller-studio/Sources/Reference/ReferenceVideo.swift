import AppKit
import AVFoundation

/// 판매자가 넣은 참고영상. 장면이 바뀌는 때를 이 맥에서 찾고, 장면마다 처음과 끝 화면을 뽑아 둔다.
struct ReferenceVideo: @unchecked Sendable {
    /// 장면 하나. `hard`는 겹침 없이 바로 바뀌었는지.
    struct Cut { var start: Double; var seconds: Double; var hard: Bool; var frames: [CGImage] = [] }

    let url: URL
    let seconds: Double
    let cuts: [Cut]
    /// 장면이 너무 많아 비슷한 장면끼리 합쳤는지.
    let merged: Bool
    var name: String { url.lastPathComponent }

    static func load(_ url: URL) async throws -> ReferenceVideo {
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first, let length = try? await asset.load(.duration).seconds, length.isFinite else {
            throw AppError("열 수 없는 영상이에요. MP4나 MOV 파일을 넣어 주세요.")
        }
        guard length >= 3 else { throw AppError("참고영상이 너무 짧아요. 3초 이상인 영상을 넣어 주세요.") }
        guard length <= Double(Settings.referenceMaxSeconds) + 0.5 else { throw AppError("참고영상은 \(Settings.referenceMaxSeconds)초까지 넣을 수 있어요. 필요한 부분만 잘라서 넣어 주세요.") }
        let (samples, times) = try await Task.detached { try sample(asset, track) }.value
        guard samples.count > 8 else { throw AppError("참고영상의 화면을 읽지 못했어요. 다른 파일로 넣어 주세요.") }
        let found = changes(samples, times), most = Settings.referenceMaxScenes - 1
        // 장면이 너무 많으면 가장 뚜렷하게 바뀐 곳만 남긴다.
        let kept = found.sorted { $0.size > $1.size }.prefix(most).sorted { $0.time < $1.time }
        let starts = [0] + kept.map(\.time), ends = kept.map(\.time) + [length]
        var cuts = zip(starts, ends).enumerated().map { i, pair in Cut(start: pair.0, seconds: pair.1 - pair.0, hard: i == 0 || kept[i - 1].hard) }

        let maker = AVAssetImageGenerator(asset: asset)
        maker.appliesPreferredTrackTransform = true
        maker.maximumSize = CGSize(width: 480, height: 480)
        maker.requestedTimeToleranceBefore = CMTime(seconds: 0.1, preferredTimescale: 600)
        maker.requestedTimeToleranceAfter = CMTime(seconds: 0.1, preferredTimescale: 600)
        for i in cuts.indices {
            for part in [0.25, 0.8] {
                try Task.checkCancellation()
                if let frame = try? await maker.image(at: CMTime(seconds: cuts[i].start + cuts[i].seconds * part, preferredTimescale: 600)).image { cuts[i].frames.append(frame) }
            }
        }
        guard cuts.allSatisfy({ !$0.frames.isEmpty }) else { throw AppError("참고영상의 화면을 읽지 못했어요. 다른 파일로 넣어 주세요.") }
        return ReferenceVideo(url: url, seconds: length, cuts: cuts, merged: found.count > most)
    }

    // MARK: 장면이 바뀌는 때 찾기

    private static let side = 48

    /// 1초에 12장쯤, 아주 작게 줄인 화면을 읽는다.
    private static func sample(_ asset: AVAsset, _ track: AVAssetTrack) throws -> ([[UInt8]], [Double]) {
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: side, kCVPixelBufferHeightKey as String: side,
        ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else { throw AppError("참고영상을 읽지 못했어요. 다른 파일로 넣어 주세요.") }
        var samples: [[UInt8]] = [], times: [Double] = [], next = 0.0
        while let buffer = output.copyNextSampleBuffer() {
            let time = CMSampleBufferGetPresentationTimeStamp(buffer).seconds
            guard time >= next, let pixels = CMSampleBufferGetImageBuffer(buffer) else { continue }
            next = time + 1.0 / 12.5
            CVPixelBufferLockBaseAddress(pixels, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
            guard let base = CVPixelBufferGetBaseAddress(pixels)?.assumingMemoryBound(to: UInt8.self) else { continue }
            let row = CVPixelBufferGetBytesPerRow(pixels), w = min(side, CVPixelBufferGetWidth(pixels)), h = min(side, CVPixelBufferGetHeight(pixels))
            var small = [UInt8](repeating: 0, count: side * side * 3)
            for y in 0..<h { for x in 0..<w { for c in 0..<3 { small[(y * side + x) * 3 + c] = base[y * row + x * 4 + c] } } }
            samples.append(small)
            times.append(time)
        }
        return (samples, times)
    }

    /// 두 화면이 다른 정도(0~1).
    private static func gap(_ a: [UInt8], _ b: [UInt8]) -> Double {
        var sum = 0
        for i in a.indices { sum += abs(Int(a[i]) - Int(b[i])) }
        return Double(sum) / Double(a.count * 255)
    }

    /// 바로 바뀐 곳과, 0.6초쯤에 걸쳐 서서히 바뀐 곳을 찾는다. 카메라나 상품이 움직인 것만으로는 나누지 않는다.
    static func changes(_ f: [[UInt8]], _ times: [Double]) -> [(time: Double, size: Double, hard: Bool)] {
        let n = f.count, step = (1..<n).map { gap(f[$0 - 1], f[$0]) }, least = 0.6
        var found: [(time: Double, size: Double, hard: Bool)] = []
        func add(_ time: Double, _ size: Double, _ hard: Bool) {
            guard time >= least, times[n - 1] - time >= least else { return }
            if let near = found.firstIndex(where: { abs($0.time - time) < least }) {
                if size > found[near].size { found[near] = (time, size, hard) }
            } else { found.append((time, size, hard)) }
        }
        for i in step.indices {
            let around = (max(0, i - 6)...min(step.count - 1, i + 6)).filter { $0 != i }.map { step[$0] }.sorted()
            // 앞뒤 화면 여러 장과 견주어, 번쩍임이나 글자 하나가 나타난 것은 뺀다.
            let lasting = gap(f[max(0, i - 2)], f[min(n - 1, i + 3)])
            if step[i] > 0.07, step[i] > 3 * around[around.count / 2] + 0.02, lasting > 0.07 {
                // 전환 효과가 있으면 여러 화면에 걸쳐 바뀐다.
                let beside = (max(0, i - 3)...min(step.count - 1, i + 3)).filter { $0 != i }.map { step[$0] }.reduce(0, +)
                add(times[i + 1], step[i] + 1, beside < step[i] * 0.7)
            }
        }
        let half = 4
        guard n > half * 4 else { return found.sorted { $0.time < $1.time } }
        let wide = (0..<n).map { $0 >= half && $0 + half < n ? gap(f[$0 - half], f[$0 + half]) : 0 }
        for i in (half * 2)..<(n - half * 2) where wide[i] > 0.12 && wide[i] == wide[(i - half)...(i + half)].max() {
            // 앞뒤가 잔잔한데 그 사이에서만 크게 바뀌었으면 장면이 넘어간 것이다.
            let before = gap(f[i - half * 2], f[i - half]), after = gap(f[i + half], f[i + half * 2])
            if max(before, after) < wide[i] * 0.45 { add(times[i], wide[i], false) }
        }
        return found.sorted { $0.time < $1.time }
    }

    // MARK: AI에 보여 줄 모음 사진

    /// 장면 번호를 적은 모음 사진. 한 장에 여섯 장면씩, 장면마다 처음과 끝 화면을 나란히 놓는다.
    var sheets: [CGImage] {
        let cell = CGSize(width: 330, height: 330)
        return stride(from: 0, to: cuts.count, by: 6).compactMap { first in
            let part = Array(cuts[first..<min(first + 6, cuts.count)]), rows = (part.count + 2) / 3
            let size = CGSize(width: cell.width * 3, height: (cell.height + 34) * CGFloat(rows))
            guard let ctx = makeContext(Int(size.width), Int(size.height)) else { return nil }
            ctx.setFillColor(.white)
            ctx.fill(CGRect(origin: .zero, size: size))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
            defer { NSGraphicsContext.restoreGraphicsState() }
            for (i, cut) in part.enumerated() {
                let x = CGFloat(i % 3) * cell.width, y = size.height - CGFloat(i / 3 + 1) * (cell.height + 34)
                ("\(first + i + 1)" as NSString).draw(at: CGPoint(x: x + 8, y: y + cell.height + 2), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 24), .foregroundColor: NSColor.red])
                for (k, frame) in cut.frames.enumerated() {
                    let room = CGSize(width: cell.width / 2 - 6, height: cell.height - 4), fit = min(room.width / CGFloat(frame.width), room.height / CGFloat(frame.height))
                    let w = CGFloat(frame.width) * fit, h = CGFloat(frame.height) * fit
                    ctx.draw(frame, in: CGRect(x: x + CGFloat(k) * cell.width / 2 + 3 + (room.width - w) / 2, y: y + (cell.height - h) / 2, width: w, height: h))
                }
            }
            return ctx.makeImage()
        }
    }
}
