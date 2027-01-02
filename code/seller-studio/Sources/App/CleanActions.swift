import CoreGraphics
import Foundation

/// 사진에서 이물질과 워터마크 지우기.
extension AppModel {
    /// 결과물과 화면에 쓸 사진. 지운 것이 있으면 그것을 쓴다.
    func picture(_ photo: Photo) -> CGImage {
        tidy && !keepOriginal.contains(photo.digest) ? cleaned[photo.digest]?.image ?? photo.image : photo.image
    }

    /// 아직 살피지 않은 사진을 살펴 지운다. 판매자에게 알릴 말을 돌려준다. 지우지 못해도 원본으로 이어서 만든다.
    func clean(_ photos: [Photo], step: @escaping @MainActor (String) -> Void) async throws -> [String] {
        guard tidy, ImageEngine.isInstalled else { return [] }
        cleanProblem = nil
        // 만든 이미지에는 지울 것이 없다.
        for photo in photos where photo.isMade { cleaned[photo.digest] = .init() }
        let all = photos, photos = photos.filter { !$0.isMade }
        guard !photos.isEmpty else { return [] }
        do {
            let results = try await PhotoCleaner.clean(photos: photos.map(\.image), keys: photos.map(\.digest)) { text in Task { @MainActor in step(text) } }
            for (photo, result) in zip(photos, results) { cleaned[photo.digest] = result }
            return cleanNotes(all)
        } catch {
            try Task.checkCancellation()
            if error is CancellationError { throw error }
            cleanProblem = "사진에서 이물질을 지우지 못했어요. (\(error.localizedDescription))"
            return ["\(cleanProblem!) 원본 사진으로 만들었어요."]
        }
    }

    /// 지운 것을 알리는 말. 원본을 쓰기로 한 사진은 지웠다고 알리지 않는다.
    func cleanNotes(_ photos: [Photo]) -> [String] {
        tidy ? PhotoCleaner.notes(photos.map { keepOriginal.contains($0.digest) ? .init() : cleaned[$0.digest] ?? .init() }) : []
    }

    func cleanNow() {
        guard !photos.isEmpty, !isBusy else { return }
        let photos = photos
        cleaning = "사진을 살펴보고 있어요"
        cleanTask = Task {
            let awake = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "이물질 지우기")
            defer { ProcessInfo.processInfo.endActivity(awake) }
            _ = try? await clean(photos) { if self.cleaning != nil { self.cleaning = $0 } }
            cleaning = nil
        }
    }

    func cancelCleaning() { cleanTask?.cancel() }
    func toggleOriginal(_ photo: Photo) { keepOriginal.formSymmetricDifference([photo.digest]) }

    /// 저장한 결과를 지워 다음에 새로 살피게 한다.
    func forgetClean(_ photo: Photo) {
        CleanStore.remove(photo.digest)
        cleaned[photo.digest] = nil
        keepOriginal.remove(photo.digest)
    }
}
