import Foundation

/// 음성 안내와 배경음악. 배경음악은 여기서 직접 합성하므로 남의 음원을 쓰지 않는다.
enum Audio {
    static let rate = 44100.0

    /// 음성이 있을 때는 음악을 작게 튼다.
    static func musicLevel(hasVoice: Bool) -> Float { hasVoice ? 0.28 : 0.8 }

    /// 음성과 음악을 섞는다. 음성이 있으면 음악을 낮춘다.
    static func mix(seconds: Double, voices: [(at: Double, samples: [Float])], music: Bool, mood: String) -> [Float] {
        let count = Int(seconds * rate)
        var out = [Float](repeating: 0, count: count)
        let hasVoice = voices.contains { !$0.samples.isEmpty }
        if music {
            let level = musicLevel(hasVoice: hasVoice)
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
