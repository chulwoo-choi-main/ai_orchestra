import CoreGraphics
import Foundation

extension ShortsRenderer {
    /// 영상 한 편의 장면 순서와 길이. 장면마다 음성과 사진을 다 보여 줄 만큼 시간을 준다.
    struct Reel {
        let copy: ShortsCopy, images: [String: Asset]
        private(set) var builders: [SceneBuilder] = []
        var scenes: [Scene] = []
        /// 동영상으로 만들 장면의 번호.
        private(set) var moving: [Int] = []
        /// 음성을 놓을 때와 소리.
        private(set) var tracks: [(at: Double, samples: [Float])] = []
        private(set) var seconds = 0.0

        init(_ copy: ShortsCopy, images: [String: Asset], voices: [[Float]], look: Look, motion: Bool) {
            (self.copy, self.images) = (copy, images)
            for (i, scene) in copy.scenes.enumerated() {
                let shown = (0..<PhotoUse.perScene).compactMap { images[ShortsCopy.key(i, $0)] }, isLast = i == copy.scenes.count - 1
                // 실제 사람이 찍혔거나 글자가 많은 등록 사진은 멈춘 채로 둔다.
                let moves = motion && !shown.isEmpty && !shown.contains { !$0.staged && (Motion.holdsPerson($0.image) || Motion.holdsText($0.image)) }
                let duration = Self.duration(i, of: copy.scenes, voices: voices, photos: shown.count, moves: moves)
                let builder = SceneBuilder(scene: scene, productName: copy.productName, assets: shown, index: i, isLast: isLast, look: look, start: seconds, duration: duration)
                builders.append(builder)
                scenes.append(builder.build())
                if moves { moving.append(i) }
                tracks.append((seconds + 0.3, voices[i]))
                seconds += duration
            }
        }

        private static func duration(_ i: Int, of scenes: [ShortsCopy.Scene], voices: [[Float]], photos: Int, moves: Bool) -> Double {
            let scene = scenes[i], shortest = moves && photos > 1 && scene.guide == nil ? Motion.shortest : Footage.shortest
            let length: Double
            if let guide = scene.guide { length = guide.seconds * stretch(scenes, voices, at: i) } else {
                let reading = min(4.2, max(2.2, 1.3 + Double(scene.caption.count + scene.sub.count) * 0.08))
                length = max(reading, Double(voices[i].count) / Audio.rate + 0.55) + (i == scenes.count - 1 ? 1.1 : 0)
            }
            return max(length, Double(photos) * shortest)
        }

        /// 참고영상의 장면 길이를 지키되, 한 문장이 덮는 장면들보다 음성이 길면 그 장면들만 같은 비율로 늘린다.
        private static func stretch(_ scenes: [ShortsCopy.Scene], _ voices: [[Float]], at i: Int) -> Double {
            guard let first = (0...i).last(where: { !voices[$0].isEmpty }) else { return 1 }
            let end = (i + 1..<scenes.count).first { !voices[$0].isEmpty } ?? scenes.count
            let room = scenes[first..<end].reduce(0) { $0 + ($1.guide?.seconds ?? 0) }
            return max(1, (Double(voices[first].count) / Audio.rate + (end == scenes.count ? 0.8 : 0.4)) / max(0.1, room))
        }
    }
}
