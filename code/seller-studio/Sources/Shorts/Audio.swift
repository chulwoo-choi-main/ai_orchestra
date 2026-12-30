import AVFoundation

/// 음성 안내와 배경음악. 배경음악은 여기서 직접 합성하므로 남의 음원을 쓰지 않는다.
enum Audio {
    static let rate = 44100.0

    /// 음성 엔진(Supertonic 3)을 설치한 곳. `install-voice.sh`가 만든다.
    private static var engine: URL { Settings.voiceEngine }

    /// 고른 목소리와 빠르기로 한국어를 읽는다. 앞뒤의 빈 소리는 잘라 낸다.
    /// 맥 기본 음성은 약관에서 상업적 이용을 허용하지 않으므로 대신 쓰지 않는다.
    static func speak(_ lines: [String], voice: Voice) async throws -> [[Float]] {
        if let sounds = await early.take(lines, voice) { return sounds }
        return try await record(lines, voice: voice)
    }

    /// 이미지를 그리는 동안 미리 녹음해 둔다. 음성은 CPU로, 이미지는 GPU로 만들어서 함께 해도 서로 거의 늦추지 않는다.
    static func prepare(_ lines: [String], voice: Voice) async { await early.start(lines, voice) }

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
        let python = engine.appendingPathComponent("env/bin/python"), model = engine.appendingPathComponent("model")
        guard let script = Bundle.main.url(forResource: "voice", withExtension: "py"),
              FileManager.default.isExecutableFile(atPath: python.path),
              FileManager.default.fileExists(atPath: model.appendingPathComponent("onnx/vocoder.onnx").path) else {
            throw AppError("음성 엔진이 설치되어 있지 않아요. code/seller-studio 폴더의 install-voice.sh를 실행하거나 음성 안내를 꺼 주세요.")
        }
        return try await Tool.withFolder { dir in
            let file = dir.appendingPathComponent("lines.json")
            try JSONEncoder().encode(lines.map(\.trimmed)).write(to: file)
            let result = try await Tool.run(python, [script.path, model.path, file.path, dir.path, voice.id, String(format: "%.2f", voice.speed)], in: dir, timeout: Settings.voiceEngineTimeout, name: "음성 엔진")
            guard result.status == 0 else { throw AppError("음성을 만들지 못했어요. 다시 시도하거나 음성 안내를 꺼 주세요. (\(result.errors.trimmed.suffix(160)))") }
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
    static func save(_ samples: [Float], to url: URL) throws {
        let peak = samples.map(abs).max() ?? 0
        guard peak > 0, let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)), let data = buffer.floatChannelData else { throw AppError("미리 듣기 소리를 만들지 못했어요.") }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        for (i, value) in samples.enumerated() { data[0][i] = value * 0.8 / peak }
        let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 96_000])
        try file.write(from: buffer)
    }

    /// 건반 느낌의 반복 음악. 글씨 느낌(mood)에 맞춰 빠르기, 화음, 박자가 달라진다.
    static func music(seconds: Double, mood: String) -> [Float] {
        let count = Int(seconds * rate)
        var out = [Float](repeating: 0, count: count)
        let (bpm, chords, pattern, kick, ring): (Double, [[Int]], [Int], [Int], Double) = switch mood {
        case "impact": (124, [[57, 60, 64, 67], [53, 57, 60, 64], [60, 64, 67, 71], [55, 59, 62, 65]], [0, 3, 1, 3, 2, 3, 1, 2], [0, 2, 4, 6], 0.18)
        case "elegant": (78, [[62, 65, 69, 72], [58, 62, 65, 69], [53, 57, 60, 64], [60, 64, 67, 70]], [0, 1, 2, 3, 2, 1, 2, 1], [], 0.55)
        case "modern": (100, [[64, 67, 71, 74], [60, 64, 67, 71], [55, 59, 62, 66], [62, 66, 69, 73]], [0, 2, 3, 0, 2, 3, 1, 2], [0, 3, 6], 0.22)
        default: (104, [[60, 64, 67, 71], [57, 60, 64, 67], [65, 69, 72, 76], [55, 59, 62, 67]], [0, 2, 1, 3, 2, 1, 3, 2], [0, 4], 0.28)
        }
        let eighth = 60.0 / bpm / 2
        func hz(_ midi: Int) -> Double { 440 * pow(2, Double(midi - 69) / 12) }
        func add(_ at: Double, _ length: Double, _ level: Double, _ wave: (Double) -> Double) {
            let start = Int(at * rate)
            for i in 0..<Int(length * rate) where start + i < count {
                out[start + i] += Float(wave(Double(i) / rate) * level)
            }
        }
        func pluck(_ at: Double, _ midi: Int, _ level: Double, _ decay: Double) {
            let w = 2 * Double.pi * hz(midi)
            add(at, decay * 4, level) { t in
                let env = min(1, t / 0.006) * exp(-t / decay)
                return env * (sin(w * t) + 0.35 * sin(2 * w * t) * exp(-t * 5) + 0.12 * sin(3 * w * t) * exp(-t * 9))
            }
        }
        var step = 0
        while Double(step) * eighth < seconds {
            let at = Double(step) * eighth, beat = step % 8, chord = chords[step / 8 % 4]
            pluck(at, chord[pattern[beat]] + 12, 0.16, ring)
            if beat == 0 { for note in chord { pluck(at, note, 0.09, 0.9) } }
            if beat == 0 || beat == 5 { pluck(at, chord[0] - 24, 0.30, 0.45) }
            if kick.contains(beat) { add(at, 0.18, 0.35) { t in sin(2 * .pi * (48 * t + 3.2 * (1 - exp(-t * 32)))) * exp(-t * 20) } }
            step += 1
        }
        let fadeIn = Int(0.3 * rate), fadeOut = Int(1.2 * rate)
        for i in 0..<count {
            if i < fadeIn { out[i] *= Float(i) / Float(fadeIn) }
            if count - i < fadeOut { out[i] *= Float(count - i) / Float(fadeOut) }
        }
        return out
    }

    /// 음성과 음악을 섞는다. 음성이 있으면 음악을 낮춘다.
    static func mix(seconds: Double, voices: [(at: Double, samples: [Float])], music: Bool, mood: String) -> [Float] {
        let count = Int(seconds * rate)
        var out = [Float](repeating: 0, count: count)
        let hasVoice = voices.contains { !$0.samples.isEmpty }
        if music {
            let level: Float = hasVoice ? 0.28 : 0.8
            for (i, value) in Audio.music(seconds: seconds, mood: mood).enumerated() { out[i] = value * level }
        }
        // 장면마다 목소리 크기가 달라지지 않게 전체를 같은 비율로 키운다.
        let loudest = voices.compactMap { $0.samples.map(abs).max() }.max() ?? 0
        for voice in voices where loudest > 0 {
            let start = Int(voice.at * rate), gain = 0.8 / loudest
            for (i, value) in voice.samples.enumerated() where start + i < count { out[start + i] += value * gain }
        }
        let peak = out.map(abs).max() ?? 0
        if peak > 0.95 { for i in 0..<count { out[i] *= 0.95 / peak } }
        return out
    }
}

extension ShortsCopy {
    /// 이 대본의 광고 음성을 미리 녹음한다.
    func record(_ voice: Voice) async { await Audio.prepare(scenes.map(\.narration), voice: voice) }
}
