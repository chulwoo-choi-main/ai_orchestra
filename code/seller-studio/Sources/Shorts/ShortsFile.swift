import AppKit
import AVFoundation

extension ShortsRenderer {
    // MARK: 파일 쓰기

    static func write(scenes: [Scene], look: Look, seconds: Double, audio: [Float], to url: URL,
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
        // 소리가 없는 장면 파일에는 빈 소리 트랙을 넣지 않는다. 넣으면 영상이 소리를 기다리며 멈출 수 있다.
        if !audio.isEmpty { writer.add(sound) }
        guard writer.startWriting() else { throw AppError("영상 파일을 만들지 못했어요. (\(writer.error?.localizedDescription ?? "알 수 없음"))") }
        writer.startSession(atSourceTime: .zero)

        let frames = Int((seconds * Double(fps)).rounded()), chunk = 4410
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        var frame = 0, sample = 0
        // 취소하거나 오류가 나면 쓰던 파일을 정리한다.
        defer { if writer.status == .writing { writer.cancelWriting() } }
        while frame < frames || sample < audio.count {
            try Task.checkCancellation()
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
                    drawFrame(Double(frame) / Double(fps), scenes: scenes, look: look, in: ctx)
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
