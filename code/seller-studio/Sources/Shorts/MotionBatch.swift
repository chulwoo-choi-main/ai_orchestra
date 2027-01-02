import CoreGraphics
import Foundation

/// 동영상 엔진에 한 번에 맡기는 장면들. 장면마다 폴더가 하나씩 있고, 엔진은 끝나면 그 안에 done이나 fail을 남긴다.
struct MotionBatch: Sendable {
    let clips: [Motion.Clip], folders: [URL]
    /// 장면마다 만들어질 그림 파일.
    let files: [[URL]]
    private let root: URL, script: URL

    private struct Job: Encodable { let prompt: String; let images: [String]; let width: Int; let height: Int; let frames: Int; let fps: Int; let seed: Int; let out: String }

    init(_ clips: [Motion.Clip]) throws {
        guard let script = Bundle.main.url(forResource: "video", withExtension: "py") else { throw AppError("앱 안에 동영상 도구가 없어요.") }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("seller-motion-\(UUID().uuidString)")
        (self.clips, self.root, self.script) = (clips, root, script)
        folders = clips.indices.map { root.appendingPathComponent("\($0)") }
        files = zip(clips, folders).map { clip, folder in (0..<clip.frames).map { folder.appendingPathComponent(String(format: "%04d.jpg", $0)) } }
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            try JSONEncoder().encode(clips.indices.map(job)).write(to: list)
        } catch {
            remove()
            throw error
        }
    }

    private var list: URL { root.appendingPathComponent("jobs.json") }

    /// 사진을 파일로 저장하고 엔진에 줄 일을 적는다.
    private func job(_ n: Int) throws -> Job {
        let clip = clips[n], size = Motion.size(clip.images[0], people: clip.people)
        let photos = try clip.images.enumerated().map { k, image -> String in
            let file = root.appendingPathComponent("\(n)-\(k).jpg")
            try image.jpeg(quality: 0.95)?.write(to: file)
            return file.path
        }
        return Job(prompt: clip.text, images: clip.holds && photos.count == 1 ? photos + photos : photos, width: size.width, height: size.height,
                   frames: clip.frames, fps: Motion.fps, seed: Int.random(in: 1...999_999), out: folders[n].path)
    }

    func remove() { try? FileManager.default.removeItem(at: root) }

    // MARK: 어디까지 했는지

    private func has(_ name: String, _ n: Int) -> Bool { FileManager.default.fileExists(atPath: folders[n].appendingPathComponent(name).path) }
    var finished: [Int] { clips.indices.filter { has("done", $0) } }
    private var ended: Int { clips.indices.filter { has("done", $0) || has("fail", $0) }.count }
    /// 되든 안 되든 모든 장면이 끝났는지.
    var isOver: Bool { ended == clips.count }

    // MARK: 만들기

    /// 엔진을 돌린다. 도중에 멈춰도 그때까지 만든 장면은 쓴다.
    func run(_ step: @escaping @Sendable (String) -> Void) async throws {
        // 다 만들 때까지 몇 장면째인지 알려 준다.
        let watch = Task {
            while !Task.isCancelled {
                step("장면을 동영상으로 만들고 있어요 (\(min(clips.count, ended + 1))/\(clips.count))\n한 장면에 15~30초쯤 걸려요")
                try? await Task.sleep(for: .seconds(1))
            }
        }
        defer {
            watch.cancel()
            LocalAI.video.add(finished.count)
        }
        do {
            let result = try await Tool.run(LocalAI.video.python, ["-B", script.path, LocalAI.video.folder.path, list.path], in: root, timeout: Settings.videoEngineTimeout, name: "동영상 엔진")
            if result.status != 0 { CommandLog.note("[동영상 엔진] \(result.errors.suffix(600))") }
        } catch is CancellationError { throw CancellationError() } catch { CommandLog.note("[동영상 엔진] \(error.localizedDescription)") }
    }

    /// 다 만든 장면부터 사이 그림을 채운다. 다음 장면을 만드는 동안 끝나므로 기다리는 시간이 줄어든다.
    func smooth() -> Task<[Int: [URL]], Never> {
        Task {
            var made: [Int: [URL]] = [:], left = Array(clips.indices)
            while !left.isEmpty, !Task.isCancelled {
                for n in left {
                    if has("done", n) { made[n] = await Smoother.fill(files[n], into: folders[n]) } else if !has("fail", n) { continue }
                    left.removeAll { $0 == n }
                }
                try? await Task.sleep(for: .milliseconds(300))
            }
            return made
        }
    }
}
