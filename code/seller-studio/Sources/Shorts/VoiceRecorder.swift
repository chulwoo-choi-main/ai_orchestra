import AVFoundation

/// 광고 음성 녹음.
extension Audio {
    /// 말하듯 읽는 음성 엔진 VoxCPM2. `install-voice.sh`가 설치한다.
    enum Engine {
        static let python = Settings.voiceEngine.appendingPathComponent("env/bin/python"), model = Settings.voiceEngine.appendingPathComponent("model")
        /// 이 목소리의 기준 소리 파일.
        static func reference(_ voice: Voice) -> URL? { Bundle.main.url(forResource: voice.id, withExtension: "wav", subdirectory: "voices/reference") }

        static var isInstalled: Bool {
            AppFolder.isWhole(Settings.voiceEngine) && FileManager.default.isExecutableFile(atPath: python.path) && FileManager.default.fileExists(atPath: model.appendingPathComponent("model.safetensors").path)
        }
    }

    /// 고른 목소리와 빠르기로 한국어를 읽는다. 앞뒤의 빈 소리는 잘라 낸다.
    /// 맥 기본 음성은 약관에서 상업적 이용을 허용하지 않으므로 대신 쓰지 않는다.
    static func speak(_ lines: [String], voice: Voice) async throws -> [[Float]] {
        guard lines.contains(where: { !$0.trimmed.isEmpty }) else { return lines.map { _ in [] } }
        guard let script = Bundle.main.url(forResource: "voice", withExtension: "py"), let reference = Engine.reference(voice), Engine.isInstalled else {
            throw AppError("음성 모델이 설치되어 있지 않아요. 왼쪽 아래 [필요한 것 설치]에서 설치하거나 음성 안내를 꺼 주세요.")
        }
        return try await Tool.withFolder { dir in
            let file = dir.appendingPathComponent("lines.json")
            try JSONEncoder().encode(lines.map(\.trimmed)).write(to: file)
            let result = try await Tool.run(Engine.python, [script.path, Engine.model.path, file.path, dir.path, reference.path, String(format: "%.2f", voice.speed)], in: dir, timeout: Settings.voiceEngineTimeout, name: "음성 엔진")
            guard result.status == 0 else { throw AppError("음성을 만들지 못했어요. 다시 시도하거나 음성 안내를 꺼 주세요. (\(result.errors.trimmed.suffix(160)))") }
            LocalAI.voice.add(lines.count { !$0.trimmed.isEmpty })
            return try lines.enumerated().map { i, _ in
                // 읽을 글자가 없는 문구는 파일이 없다.
                let sound = dir.appendingPathComponent("\(i).wav")
                return FileManager.default.fileExists(atPath: sound.path) ? try read(sound) : []
            }
        }
    }

    /// 소리 파일을 영상과 같은 44.1kHz로 바꿔 읽는다.
    private static func read(_ url: URL) throws -> [Float] {
        guard let file = try? AVAudioFile(forReading: url), file.length > 0,
              let source = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: source)) != nil,
              let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let converter = AVAudioConverter(from: file.processingFormat, to: format),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(Double(file.length) * rate / file.processingFormat.sampleRate) + 4096) else {
            throw AppError("만든 음성을 읽지 못했어요. 다시 시도해 주세요.")
        }
        var sent = false
        let status = converter.convert(to: buffer, error: nil) { _, state in
            state.pointee = sent ? .endOfStream : .haveData
            defer { sent = true }
            return sent ? nil : source
        }
        guard status != .error, let data = buffer.floatChannelData else { throw AppError("만든 음성을 읽지 못했어요. 다시 시도해 주세요.") }
        let samples = Array(UnsafeBufferPointer(start: data[0], count: Int(buffer.frameLength)))
        guard let first = samples.firstIndex(where: { abs($0) > 0.005 }),
              let last = samples.lastIndex(where: { abs($0) > 0.005 }) else { return [] }
        return Array(samples[first...last])
    }

    /// 미리 듣기 소리를 작은 파일(AAC)로 저장한다. 목소리마다 크기를 같게 맞춘다.
    static func save(_ samples: [Float], to url: URL, peak level: Float = 0.8) throws {
        let peak = samples.map(abs).max() ?? 0
        guard peak > 0, let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)), let data = buffer.floatChannelData else { throw AppError("소리 파일을 만들지 못했어요.") }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        for (i, value) in samples.enumerated() { data[0][i] = value * level / peak }
        let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 96_000])
        try file.write(from: buffer)
    }
}
