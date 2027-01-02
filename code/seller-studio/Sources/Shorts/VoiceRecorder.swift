import AVFoundation

/// 광고 음성 녹음.
extension Audio {
    /// 목소리를 만드는 음성 엔진.
    enum Engine {
        /// 또박또박 읽는 Supertonic 3. `install-voice.sh`가 설치한다.
        case clear
        /// 말하듯 읽는 VoxCPM2. `install-voice-natural.sh`가 설치한다.
        case natural

        init(_ voice: Voice) { self = voice.kind.isNatural ? .natural : .clear }

        private var folder: URL { self == .natural ? Settings.voiceNatural : Settings.voiceEngine }
        var python: URL { folder.appendingPathComponent("env/bin/python") }
        var model: URL { folder.appendingPathComponent("model") }
        private var weights: String { self == .natural ? "model.safetensors" : "onnx/vocoder.onnx" }
        var script: URL? { Bundle.main.url(forResource: self == .natural ? "voice_natural" : "voice", withExtension: "py") }
        /// 엔진에 알려 줄 목소리. 말하듯 읽는 엔진은 기준 소리 파일을 받는다.
        func speaker(_ id: String) -> String? { self == .clear ? id : Bundle.main.url(forResource: id, withExtension: "wav", subdirectory: "voices/natural")?.path }

        var isInstalled: Bool {
            AppFolder.isWhole(folder) && FileManager.default.isExecutableFile(atPath: python.path) && FileManager.default.fileExists(atPath: model.appendingPathComponent(weights).path)
        }
    }

    /// 고른 목소리와 빠르기로 한국어를 읽는다. 앞뒤의 빈 소리는 잘라 낸다.
    /// 맥 기본 음성은 약관에서 상업적 이용을 허용하지 않으므로 대신 쓰지 않는다.
    static func speak(_ lines: [String], voice: Voice) async throws -> [[Float]] {
        if let sounds = await early.take(lines, voice) { return sounds }
        return try await record(lines, voice: voice)
    }

    /// 이미지를 그리는 동안 미리 녹음해 둔다. 음성은 CPU로, 이미지는 GPU로 만들어서 함께 해도 서로 거의 늦추지 않는다.
    /// 말하듯 읽는 엔진은 GPU를 쓰므로 미리 하지 않고, 이미지를 다 그린 뒤에 녹음한다.
    static func prepare(_ lines: [String], voice: Voice) async { if Engine(voice) == .clear { await early.start(lines, voice) } }

    private static let early = Early()
    private actor Early {
        private var key: [String] = [], task: Task<[[Float]], Error>?
        private static func key(_ lines: [String], _ voice: Voice) -> [String] { lines + [voice.id, "\(voice.speed)"] }

        func start(_ lines: [String], _ voice: Voice) {
            task?.cancel()
            key = Self.key(lines, voice)
            task = Task { try await Audio.record(lines, voice: voice) }
        }

        /// 같은 문구와 목소리로 미리 녹음한 것이 있으면 한 번 내준다. 실패했거나 문구가 바뀌었으면 nil이라 새로 녹음한다.
        func take(_ lines: [String], _ voice: Voice) async -> [[Float]]? {
            guard let made = task else { return nil }
            task = nil
            guard key == Self.key(lines, voice) else { made.cancel(); return nil }
            return await withTaskCancellationHandler { try? await made.value } onCancel: { made.cancel() }
        }
    }

    private static func record(_ lines: [String], voice: Voice) async throws -> [[Float]] {
        guard lines.contains(where: { !$0.trimmed.isEmpty }) else { return lines.map { _ in [] } }
        let engine = Engine(voice)
        guard let script = engine.script, let speaker = engine.speaker(voice.id), engine.isInstalled else {
            throw AppError("고른 목소리의 음성 모델이 설치되어 있지 않아요. 왼쪽 아래 [필요한 것 설치]에서 설치하거나, 다른 목소리를 고르거나, 음성 안내를 꺼 주세요.")
        }
        return try await Tool.withFolder { dir in
            let file = dir.appendingPathComponent("lines.json")
            try JSONEncoder().encode(lines.map(\.trimmed)).write(to: file)
            let result = try await Tool.run(engine.python, [script.path, engine.model.path, file.path, dir.path, speaker, String(format: "%.2f", voice.speed)], in: dir, timeout: Settings.voiceEngineTimeout, name: "음성 엔진")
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

extension ShortsCopy {
    /// 이 대본의 광고 음성을 미리 녹음한다.
    func record(_ voice: Voice) async { await Audio.prepare(scenes.map(\.narration), voice: voice) }
}
