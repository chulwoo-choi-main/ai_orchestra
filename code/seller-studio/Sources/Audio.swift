import AVFoundation

/// 음성 안내와 배경음악. 배경음악은 여기서 직접 합성하므로 남의 음원을 쓰지 않는다.
enum Audio {
    static let rate = 44100.0

    /// 맥에 들어 있는 한국어 음성으로 읽는다. 앞뒤의 빈 소리는 잘라 낸다.
    static func speak(_ text: String) async throws -> [Float] {
        guard !text.trimmed.isEmpty else { return [] }
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("seller-voice-\(UUID().uuidString)")
        let input = base.appendingPathExtension("txt"), output = base.appendingPathExtension("wav")
        defer { for url in [input, output] { try? FileManager.default.removeItem(at: url) } }
        try text.write(to: input, atomically: true, encoding: .utf8)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        process.arguments = ["-v", "Yuna", "-r", "200", "-f", input.path, "-o", output.path, "--data-format=LEI16@44100"]
        process.standardError = FileHandle.nullDevice
        try process.run()
        let start = Date()
        while process.isRunning {
            if Task.isCancelled { process.terminate(); throw CancellationError() }
            if Date().timeIntervalSince(start) > 30 { process.terminate(); break }
            try? await Task.sleep(for: .milliseconds(40))
        }
        guard process.terminationStatus == 0, let file = try? AVAudioFile(forReading: output), file.length > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil, let data = buffer.floatChannelData else {
            throw AppError("한국어 음성을 만들지 못했어요. 시스템 설정의 손쉬운 사용에서 한국어 음성(유나)을 내려받거나 음성 안내를 꺼 주세요.")
        }
        let samples = Array(UnsafeBufferPointer(start: data[0], count: Int(buffer.frameLength)))
        guard let first = samples.firstIndex(where: { abs($0) > 0.005 }),
              let last = samples.lastIndex(where: { abs($0) > 0.005 }) else { return [] }
        return Array(samples[first...last])
    }

    /// 부드러운 건반 느낌의 반복 음악.
    static func music(seconds: Double) -> [Float] {
        let count = Int(seconds * rate)
        var out = [Float](repeating: 0, count: count)
        let eighth = 60.0 / 104 / 2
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
        let chords = [[60, 64, 67, 71], [57, 60, 64, 67], [65, 69, 72, 76], [55, 59, 62, 67]]
        let pattern = [0, 2, 1, 3, 2, 1, 3, 2]
        var step = 0
        while Double(step) * eighth < seconds {
            let at = Double(step) * eighth, beat = step % 8, chord = chords[step / 8 % 4]
            pluck(at, chord[pattern[beat]] + 12, 0.16, 0.28)
            if beat == 0 { for note in chord { pluck(at, note, 0.09, 0.9) } }
            if beat == 0 || beat == 5 { pluck(at, chord[0] - 24, 0.30, 0.45) }
            if beat % 4 == 0 { add(at, 0.18, 0.35) { t in sin(2 * .pi * (48 * t + 3.2 * (1 - exp(-t * 32)))) * exp(-t * 20) } }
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
    static func mix(seconds: Double, voices: [(at: Double, samples: [Float])], music: Bool) -> [Float] {
        let count = Int(seconds * rate)
        var out = [Float](repeating: 0, count: count)
        let hasVoice = voices.contains { !$0.samples.isEmpty }
        if music {
            let level: Float = hasVoice ? 0.28 : 0.8
            for (i, value) in Audio.music(seconds: seconds).enumerated() { out[i] = value * level }
        }
        for voice in voices {
            let peak = voice.samples.map(abs).max() ?? 0
            guard peak > 0 else { continue }
            let start = Int(voice.at * rate), gain = 0.8 / peak
            for (i, value) in voice.samples.enumerated() where start + i < count { out[start + i] += value * gain }
        }
        let peak = out.map(abs).max() ?? 0
        if peak > 0.95 { for i in 0..<count { out[i] *= 0.95 / peak } }
        return out
    }
}
