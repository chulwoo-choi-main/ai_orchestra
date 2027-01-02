import Foundation

extension AppModel {
    /// 제품 이미지를 만들 수 없는 까닭. 만들 수 있으면 nil.
    var shootBlocker: String? {
        if photos.isEmpty { return "제품 사진을 먼저 올려 주세요" }
        if filters.isEmpty, info.ownLines.isEmpty { return "필터를 고르거나 특징을 적어 주세요" }
        if !filters.isEmpty, ShootFilter.used(filters).isEmpty { return "성별을 고르거나 다른 필터를 골라 주세요" }
        if shootRun.phase.isWorking { return "만들고 있어요" }
        return isBusy ? "다른 작업이 끝나면 만들 수 있어요" : nil
    }

    /// 올린 사진과 고른 필터로, 필터가 없으면 적은 특징으로 새 제품 이미지를 만든다.
    func makeShoot() {
        guard shootBlocker == nil else { return }
        // 만든 이미지를 보고 또 만들면 상품이 조금씩 달라지므로, 실제 사진이 있으면 그것만 쓴다.
        let own = photos.filter { !$0.isMade }, photos = own.isEmpty ? photos : own, info = info, filters = filters, count = shootCount
        start(\.shootRun, hasResult: { self.shoot != nil }) { [self] step in
            let cleaned = try await clean(photos, step: step)
            try Task.checkCancellation()
            var made = try await PhotoShoot.make(photos: photos.map(picture), info: info, filters: filters, count: count) { text in Task { @MainActor in step(text) } }
            made.notes = cleaned + made.notes
            shoot = made
        }
    }
}
