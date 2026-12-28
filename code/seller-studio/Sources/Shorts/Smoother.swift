import AppKit
import CoreImage
import VideoToolbox

/// 1초에 12장인 그림 사이를 채워 매끄럽게 한다. 맥에 들어 있는 프레임 보간 기능을 쓴다.
enum Smoother {
    /// 원래 그림 사이마다 두 장씩 넣는다. 쓸 수 없는 맥이면 원래 그림을 그대로 돌려준다.
    static func fill(_ files: [URL], into dir: URL) async -> [URL] {
        guard #available(macOS 15.4, *), let made = try? await convert(files, into: dir) else { return files }
        return made
    }

    @available(macOS 15.4, *)
    private static func convert(_ files: [URL], into dir: URL) async throws -> [URL] {
        guard let first = CGImage.load(files[0]), VTFrameRateConversionConfiguration.isSupported,
              let config = VTFrameRateConversionConfiguration(frameWidth: first.width, frameHeight: first.height, usePrecomputedFlow: false,
                                                              qualityPrioritization: .normal, revision: VTFrameRateConversionConfiguration.defaultRevision)
        else { throw AppError("프레임 보간을 쓸 수 없어요.") }
        let context = CIContext(), space = CGColorSpace(name: CGColorSpace.sRGB)!
        func buffer(_ attributes: [String: Any]) throws -> CVPixelBuffer {
            var made: CVPixelBuffer?
            let format = (attributes[kCVPixelBufferPixelFormatTypeKey as String] as? [NSNumber])?.first ?? attributes[kCVPixelBufferPixelFormatTypeKey as String] as? NSNumber ?? NSNumber(value: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange)
            CVPixelBufferCreate(nil, first.width, first.height, format.uint32Value, attributes as CFDictionary, &made)
            guard let made else { throw AppError("그림을 담을 메모리가 부족해요.") }
            return made
        }
        func frame(_ file: URL, _ i: Int) throws -> VTFrameProcessorFrame {
            guard let image = CGImage.load(file) else { throw AppError("그림을 읽지 못했어요.") }
            let pixels = try buffer(config.sourcePixelBufferAttributes)
            context.render(CIImage(cgImage: image), to: pixels, bounds: CGRect(x: 0, y: 0, width: first.width, height: first.height), colorSpace: space)
            guard let frame = VTFrameProcessorFrame(buffer: pixels, presentationTimeStamp: CMTime(value: CMTimeValue(i * 3), timescale: 36)) else { throw AppError("그림을 읽지 못했어요.") }
            return frame
        }
        let processor = VTFrameProcessor()
        try processor.startSession(configuration: config)
        defer { processor.endSession() }
        var out: [URL] = [], now = try frame(files[0], 0)
        for i in files.indices {
            out.append(files[i])
            guard i + 1 < files.count else { break }
            try Task.checkCancellation()
            let next = try frame(files[i + 1], i + 1)
            let between = try (1...2).map { n -> VTFrameProcessorFrame in
                guard let frame = VTFrameProcessorFrame(buffer: try buffer(config.destinationPixelBufferAttributes), presentationTimeStamp: CMTime(value: CMTimeValue(i * 3 + n), timescale: 36)) else { throw AppError("그림을 만들지 못했어요.") }
                return frame
            }
            guard let job = VTFrameRateConversionParameters(sourceFrame: now, nextFrame: next, opticalFlow: nil, interpolationPhase: [1.0 / 3, 2.0 / 3], submissionMode: .sequential, destinationFrames: between) else { throw AppError("그림을 만들지 못했어요.") }
            try await processor.process(parameters: job)
            for (n, frame) in between.enumerated() {
                let file = dir.appendingPathComponent(String(format: "%04d-%d.jpg", i, n + 1)), image = CIImage(cvPixelBuffer: frame.buffer)
                guard let made = context.createCGImage(image, from: image.extent, format: .RGBA8, colorSpace: space) else { throw AppError("그림을 만들지 못했어요.") }
                try made.jpeg(quality: 0.93)?.write(to: file)
                out.append(file)
            }
            now = next
        }
        return out
    }
}

extension CGImage {
    static func load(_ file: URL) -> CGImage? {
        CGImageSourceCreateWithURL(file as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    }
}
