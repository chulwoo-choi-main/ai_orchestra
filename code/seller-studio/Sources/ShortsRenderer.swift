import AppKit
import AVFoundation
import Vision

/// 사진과 문구로 1080x1920 세로 영상을 만든다.
enum ShortsRenderer {
    static let width = 1080, height = 1920, fps = 30
    static let transition = 0.4

    /// 앱 버튼에 가리지 않는 글자 영역. y는 위에서부터 잰 값.
    static let textX: CGFloat = 80, textWidth: CGFloat = 860

    private struct Scene {
        let start: Double, duration: Double
        let background: CGColor
        let card: CGRect          // 위에서부터 잰 좌표
        let photo: CGImage
        let zoom: (from: CGFloat, to: CGFloat)
        let focus: (from: CGPoint, to: CGPoint)
        let overlay: CGImage
        let full: Bool            // 사진이 화면 전체를 채운다
        let light: Bool           // 사진 위쪽이 밝다
    }

    static func render(copy: ShortsCopy, info: ProductInfo, assets: [Asset], voice: Bool, music: Bool,
                       to url: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        var voices: [[Float]] = []
        for scene in copy.scenes { voices.append(voice ? try await Audio.speak(scene.narration) : []) }

        var scenes: [Scene] = [], tracks: [(at: Double, samples: [Float])] = []
        var time = 0.0, used: [Int: Int] = [:]
        let accent = RGB(hex: copy.accentColor) ?? RGB.dominant(in: assets[0].image)
        for (i, scene) in copy.scenes.enumerated() {
            let reading = min(4.5, max(2.6, 1.6 + Double(scene.caption.count) * 0.08))
            let isLast = i == copy.scenes.count - 1
            let duration = max(reading, Double(voices[i].count) / Audio.rate + 0.75) + (isLast ? 0.9 : 0)
            let index = min(max(1, scene.photo), assets.count) - 1
            let repeats = used[index, default: 0]
            used[index] = repeats + 1
            scenes.append(try makeScene(copy: copy, info: info, caption: scene.caption, asset: assets[index], index: i, isLast: isLast,
                                        repeats: repeats, accent: accent, start: time, duration: duration))
            tracks.append((time + 0.35, voices[i]))
            time += duration
        }
        let audio = Audio.mix(seconds: time, voices: tracks, music: music)
        try await write(scenes: scenes, seconds: time, audio: audio, to: url, progress: progress)
    }

    // MARK: 장면 준비

    private static func makeScene(copy: ShortsCopy, info: ProductInfo, caption: String, asset: Asset, index: Int, isLast: Bool,
                                  repeats: Int, accent: RGB, start: Double, duration: Double) throws -> Scene {
        let photo = asset.image
        let backgrounds = [accent, accent.mixed(.white, 0.88), .ink]
        let background = isLast ? accent : backgrounds[index % 3]
        // 연출 이미지는 화면을 채우고 그늘 위에 흰 글자를 올린다. 상품이 잘리면 카드로 보여 준다.
        let screen = CGFloat(width) / CGFloat(height)
        let screenCrop = productCrop(photo, preferred: screen, closest: 0.85)
        // 마지막 장면은 상품명과 가격이 사진과 겹치지 않게 카드로 보여 준다.
        let full = asset.staged && !isLast && abs(screenCrop.width / screenCrop.height - screen) < 0.03
        let upper = photo.cropping(to: CGRect(x: screenCrop.minX, y: screenCrop.minY, width: screenCrop.width, height: screenCrop.height * 0.35))
        let light = (upper?.brightness ?? 0) > 0.62
        let color = full ? (light ? RGB.ink : .white) : background.textColor

        // 제목은 위쪽, 사진은 아래쪽. 마지막 장면은 사진 밑에 상품명과 가격을 넣는다.
        let captionTop: CGFloat = 230, captionMax: CGFloat = 340
        let text = fit(caption, width: textWidth, height: captionMax, size: index == 0 ? 112 : 96, weight: "Heavy", color: color)
        let captionHeight = ceil(text.height)
        let price = info.displayPrice
        let footer: CGFloat = isLast ? (price.isEmpty ? 110 : 200) : 0
        let areaTop = captionTop + captionHeight + 60, areaBottom: CGFloat = 1530 - footer
        let crop = full ? screenCrop : productCrop(photo, preferred: 920 / (areaBottom - areaTop))
        let aspect = crop.width / crop.height
        var size = CGSize(width: 920, height: 920 / aspect)
        if size.height > areaBottom - areaTop { size = CGSize(width: (areaBottom - areaTop) * aspect, height: areaBottom - areaTop) }
        let top = areaTop + (areaBottom - areaTop - size.height) / 2
        let card = full ? CGRect(x: 0, y: 0, width: width, height: height)
            : CGRect(x: (CGFloat(width) - size.width) / 2, y: top, width: size.width, height: size.height)
        let footerTop = card.maxY

        guard let ctx = makeContext(width, height) else { throw AppError("영상을 그릴 메모리가 부족해요.") }
        draw(text.string, in: ctx, x: textX, top: captionTop, width: text.width, height: captionHeight + 10)
        if isLast {
            let name = fit(copy.productName, width: textWidth, height: 64, size: 50, weight: "Bold", color: color)
            draw(name.string, in: ctx, x: textX, top: footerTop + 34, width: textWidth, height: 70)
            if !price.isEmpty {
                let label = fit(price, width: textWidth, height: 100, size: 80, weight: "Heavy", color: color)
                draw(label.string, in: ctx, x: textX, top: footerTop + 98, width: textWidth, height: 104)
            }
        }
        if asset.staged {
            let note = fit("AI로 연출한 이미지", width: 400, height: 40, size: 26, weight: "Medium", color: color)
            ctx.setAlpha(0.8)
            draw(note.string, in: ctx, x: textX, top: 1560, width: 400, height: 40)
            ctx.setAlpha(1)
        }
        guard let overlay = ctx.makeImage() else { throw AppError("자막을 그리지 못했어요.") }

        // 같은 사진이 다시 나오면 다른 부분을 가까이 보여 준다.
        let mid = CGPoint(x: 0.5, y: 0.5)
        let moves: [((CGFloat, CGFloat), (CGPoint, CGPoint))] = [
            ((1.0, 1.08), (mid, mid)),
            ((1.30, 1.40), (CGPoint(x: 0.42, y: 0.52), CGPoint(x: 0.52, y: 0.50))),
            ((1.12, 1.0), (mid, mid)),
            ((1.50, 1.40), (CGPoint(x: 0.56, y: 0.45), CGPoint(x: 0.50, y: 0.50))),
        ]
        let move = isLast ? moves[0] : moves[repeats % 4]
        let scaled = photo.cropping(to: crop) ?? photo
        return Scene(start: start, duration: duration, background: background.cg, card: card, photo: scaled,
                     zoom: move.0, focus: move.1, overlay: overlay, full: full, light: light)
    }

    /// 사진에서 상품이 있는 곳을 찾아, 상품이 잘리지 않으면서 카드를 크게 채우는 영역을 고른다.
    private static func productCrop(_ photo: CGImage, preferred: CGFloat, closest: CGFloat = 0.6) -> CGRect {
        let w = CGFloat(photo.width), h = CGFloat(photo.height), full = CGRect(x: 0, y: 0, width: w, height: h)
        let request = VNGenerateObjectnessBasedSaliencyImageRequest()
        try? VNImageRequestHandler(cgImage: photo).perform([request])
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

    /// 주어진 칸에 들어갈 때까지 글자를 줄이고, 줄마다 길이가 비슷하도록 폭을 맞춘다.
    private static func fit(_ text: String, width: CGFloat, height: CGFloat, size: CGFloat, weight: String, color: RGB)
        -> (string: NSAttributedString, width: CGFloat, height: CGFloat) {
        var size = size
        while true {
            let style = NSMutableParagraphStyle()
            style.lineBreakStrategy = .hangulWordPriority
            style.lineBreakMode = .byWordWrapping
            style.lineHeightMultiple = 1.02
            let font = NSFont(name: "AppleSDGothicNeo-\(weight)", size: size) ?? .systemFont(ofSize: size, weight: .heavy)
            let string = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color.ns, .paragraphStyle: style, .kern: -size * 0.02])
            func measure(_ width: CGFloat) -> CGFloat {
                string.boundingRect(with: CGSize(width: width, height: 10000), options: [.usesLineFragmentOrigin, .usesFontLeading]).height
            }
            let tall = measure(width)
            let widest = text.split(separator: " ").map { NSAttributedString(string: String($0), attributes: [.font: font]).size().width }.max() ?? 0
            if (tall <= height && widest <= width) || size < 30 {
                var narrow = width
                while narrow - 20 > widest, measure(narrow - 20) <= tall + 1 { narrow -= 20 }
                return (string, narrow, min(tall, height))
            }
            size *= 0.94
        }
    }

    private static func draw(_ string: NSAttributedString, in ctx: CGContext, x: CGFloat, top: CGFloat, width: CGFloat, height: CGFloat) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        string.draw(with: CGRect(x: x, y: CGFloat(ctx.height) - top - height, width: width, height: height),
                    options: [.usesLineFragmentOrigin, .usesFontLeading])
        NSGraphicsContext.restoreGraphicsState()
    }

    // MARK: 프레임 그리기

    private static func ease(_ t: Double) -> CGFloat { CGFloat(1 - pow(1 - min(1, max(0, t)), 3)) }

    private static func drawScene(_ s: Scene, at local: Double, in ctx: CGContext, still: Bool = false) {
        let full = CGRect(x: 0, y: 0, width: width, height: height)
        ctx.setFillColor(s.background)
        ctx.fill(full)

        let p = CGFloat(min(1, max(0, local / (s.duration + transition))))
        let card = CGRect(x: s.card.minX, y: CGFloat(height) - s.card.maxY, width: s.card.width, height: s.card.height)
        let cover = max(card.width / CGFloat(s.photo.width), card.height / CGFloat(s.photo.height))
        let zoom = cover * (s.zoom.from + (s.zoom.to - s.zoom.from) * p)
        let w = CGFloat(s.photo.width) * zoom, h = CGFloat(s.photo.height) * zoom
        let fx = s.focus.from.x + (s.focus.to.x - s.focus.from.x) * p, fy = s.focus.from.y + (s.focus.to.y - s.focus.from.y) * p
        // 사진이 카드를 항상 꽉 채우게 한다.
        let x = min(card.minX, max(card.maxX - w, card.midX - w * fx))
        let y = min(card.minY, max(card.maxY - h, card.midY - h * fy))
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: card, cornerWidth: s.full ? 0 : 32, cornerHeight: s.full ? 0 : 32, transform: nil))
        ctx.clip()
        ctx.interpolationQuality = .medium
        ctx.draw(s.photo, in: CGRect(x: x, y: y, width: w, height: h))
        ctx.restoreGState()

        if s.full {
            ctx.saveGState()
            ctx.clip(to: full)
            CGImage.veil(ctx, light: s.light, height: CGFloat(height))
            ctx.restoreGState()
        }

        let t = still ? 1 : ease((local - 0.12) / 0.4)
        ctx.saveGState()
        ctx.setAlpha(t)
        ctx.draw(s.overlay, in: full.offsetBy(dx: 0, dy: -(1 - t) * 44))
        ctx.restoreGState()
    }

    private static func drawFrame(_ time: Double, scenes: [Scene], in ctx: CGContext) {
        let i = scenes.lastIndex { $0.start <= time } ?? 0
        let local = time - scenes[i].start
        guard i > 0, local < transition else { return drawScene(scenes[i], at: local, in: ctx, still: i == 0) }
        // 다음 장면이 아래에서 밀고 올라온다.
        let p = ease(local / transition), h = CGFloat(height)
        ctx.saveGState()
        ctx.translateBy(x: 0, y: h * p)
        drawScene(scenes[i - 1], at: scenes[i - 1].duration + local, in: ctx, still: true)
        ctx.restoreGState()
        ctx.saveGState()
        ctx.translateBy(x: 0, y: -h * (1 - p))
        drawScene(scenes[i], at: local, in: ctx)
        ctx.restoreGState()
    }

    // MARK: 파일 쓰기

    private static func write(scenes: [Scene], seconds: Double, audio: [Float], to url: URL,
                              progress: @escaping @Sendable (Double) -> Void) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 10_000_000, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoExpectedSourceFrameRateKey: fps, AVVideoMaxKeyFrameIntervalKey: fps * 2,
            ],
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
        ])
        let sound = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: Audio.rate, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 192_000,
        ])
        video.expectsMediaDataInRealTime = false
        sound.expectsMediaDataInRealTime = false
        writer.add(video)
        writer.add(sound)
        guard writer.startWriting() else { throw AppError("영상 파일을 만들지 못했어요. (\(writer.error?.localizedDescription ?? "알 수 없음"))") }
        writer.startSession(atSourceTime: .zero)

        let frames = Int((seconds * Double(fps)).rounded()), chunk = 4410
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        var frame = 0, sample = 0
        while frame < frames || sample < audio.count {
            if Task.isCancelled { writer.cancelWriting(); throw CancellationError() }
            guard writer.status == .writing else { break }
            var worked = false
            if sample < audio.count, sound.isReadyForMoreMediaData {
                let end = min(audio.count, sample + chunk)
                if sound.append(try soundBuffer(audio[sample..<end], at: sample)) { sample = end; worked = true }
                if sample == audio.count { sound.markAsFinished() }
            }
            if frame < frames, video.isReadyForMoreMediaData, let pool = adaptor.pixelBufferPool {
                try autoreleasepool {
                    var buffer: CVPixelBuffer?
                    CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
                    guard let buffer else { throw AppError("영상을 그릴 메모리가 부족해요.") }
                    CVPixelBufferLockBaseAddress(buffer, [])
                    defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
                    guard let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height, bitsPerComponent: 8,
                                              bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: space,
                                              bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
                    else { throw AppError("영상을 그릴 메모리가 부족해요.") }
                    drawFrame(Double(frame) / Double(fps), scenes: scenes, in: ctx)
                    if adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(fps))) {
                        frame += 1
                        worked = true
                    }
                }
                if frame == frames { video.markAsFinished() }
                if frame % 10 == 0 { progress(Double(frame) / Double(frames)) }
            }
            if !worked { try? await Task.sleep(for: .milliseconds(3)) }
        }
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw AppError("영상을 저장하지 못했어요. 저장 공간을 확인해 주세요. (\(writer.error?.localizedDescription ?? "알 수 없음"))")
        }
        progress(1)
    }

    private static func soundBuffer(_ mono: ArraySlice<Float>, at position: Int) throws -> CMSampleBuffer {
        var stereo = [Int16]()
        stereo.reserveCapacity(mono.count * 2)
        for value in mono {
            let v = Int16(max(-1, min(1, value)) * 32767)
            stereo.append(v)
            stereo.append(v)
        }
        var format = AudioStreamBasicDescription(
            mSampleRate: Audio.rate, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
            mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 2, mBitsPerChannel: 16, mReserved: 0)
        var description: CMAudioFormatDescription?
        CMAudioFormatDescriptionCreate(allocator: nil, asbd: &format, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil,
                                       extensions: nil, formatDescriptionOut: &description)
        let bytes = stereo.count * 2
        var block: CMBlockBuffer?
        CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: bytes, blockAllocator: nil, customBlockSource: nil,
                                           offsetToData: 0, dataLength: bytes, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
        guard let block, let description else { throw AppError("소리를 만들지 못했어요.") }
        CMBlockBufferReplaceDataBytes(with: stereo, blockBuffer: block, offsetIntoDestination: 0, dataLength: bytes)
        var result: CMSampleBuffer?
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(
            allocator: nil, dataBuffer: block, formatDescription: description, sampleCount: mono.count,
            presentationTimeStamp: CMTime(value: CMTimeValue(position), timescale: CMTimeScale(Audio.rate)),
            packetDescriptions: nil, sampleBufferOut: &result)
        guard let result else { throw AppError("소리를 만들지 못했어요.") }
        return result
    }
}
