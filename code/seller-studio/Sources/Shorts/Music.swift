import Foundation

/// 배경음악 합성.
extension Audio {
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
}
