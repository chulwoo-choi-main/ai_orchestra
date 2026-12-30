import Foundation

extension AppModel {
    /// 제품 이미지를 만들 수 없는 까닭. 만들 수 있으면 nil.
    var shootBlocker: String? {
        if photos.isEmpty { return "제품 사진을 먼저 올려 주세요" }
        if filters.isEmpty { return "필터를 하나 이상 골라 주세요" }
        if shootRun.phase.isWorking { return "만들고 있어요" }
        return isBusy ? "다른 작업이 끝나면 만들 수 있어요" : nil
    }

    /// 올린 사진과 고른 필터로 새 제품 이미지를 만든다.
    func makeShoot() {
        guard shootBlocker == nil else { return }
        let photos = photos, info = info, filters = filters, count = shootCount
        start(\.shootRun, hasResult: { self.shoot != nil }) { [self] step in
            let cleaned = try await clean(photos, step: step)
            try Task.checkCancellation()
            var made = try await PhotoShoot.make(photos: photos.map(picture), info: info, filters: filters, count: count) { text in Task { @MainActor in step(text) } }
            made.notes = cleaned + made.notes
            shoot = made
        }
    }
}
