import CoreGraphics

/// 숏폼과 상세페이지를 만들 때 함께 쓰는 순서.
extension AppModel {
    /// `ai`는 새로 만들고, `basic`은 AI 없이 만들고, `edited`는 화면에서 고친 문구로 다시 만든다.
    enum Source { case ai, basic, edited }

    /// 파일로 만들기 전의 문구, 이미지, 비교 결과.
    struct Draft<Copy: SellingCopy> { var copy: Copy, images: [String: Asset], market: MarketReport? }

    /// 등록한 사진. 지운 것이 있으면 그것을 쓴다.
    func real(_ photos: [Photo]) -> [Asset] { photos.map { Asset(id: $0.id, image: picture($0), staged: false) } }

    /// AI 없이 만든 문구에 등록한 사진을 넣는다.
    func basic<Copy: SellingCopy>(_ copy: Copy, _ photos: [Photo], images: [String: Asset]) -> Draft<Copy> {
        var copy = copy
        copy.checkItems = cleanNotes(photos) + copy.checkItems
        return Draft(copy: copy, images: images, market: nil)
    }

    /// 올린 사진 가운데 AI로 만든 이미지를 표시한다. 올릴 글과 상세페이지의 AI 안내가 이것을 본다.
    func marked<Copy: SellingCopy>(_ draft: Draft<Copy>, _ photos: [Photo]) -> Draft<Copy> {
        let made = photos.filter(\.isMade).map(picture)
        guard !made.isEmpty else { return draft }
        var draft = draft, used = Set<ObjectIdentifier>()
        for (key, asset) in draft.images where made.contains(where: { $0 === asset.image }) { draft.images[key]?.isMade = true; used.insert(ObjectIdentifier(asset.image)) }
        let note = "장은 AI로 만든 제품 이미지예요. 실제 상품과 색, 모양, 글자가 같은지 확인해 주세요."
        draft.copy.checkItems.removeAll { $0.hasSuffix(note) }
        if !used.isEmpty { draft.copy.checkItems.insert("올린 사진 가운데 \(used.count)\(note)", at: 0) }
        return draft
    }

    /// 사용자가 뺀 이미지를 빼고 돌려준다.
    func used(_ images: [String: Asset]) -> [String: Asset] { images.filter { !excluded.contains($0.value.id) } }

    /// 비교 결과는 두 탭이 함께 쓴다. 이미지는 문구가 정해진 뒤 설명에 맞춰 새로 만든다.
    func compare(_ photos: [Photo], _ info: ProductInfo, search: Bool = true, step: @escaping @MainActor (String) -> Void) async throws -> Prep {
        guard enhance else { return Prep(key: "") }
        let key = prepKey(photos, info), old = prep?.key == key ? prep : nil
        let result = try await Studio.compare(photos: photos.map(\.image), info: info, key: key, reuse: old, search: search) { text in Task { @MainActor in step(text) } }
        prep = result
        if result.outOfQuota, !ImageEngine.isInstalled { throw AppError("\(result.notes.last ?? "") \(Studio.photoOnly)") }
        return result
    }

    /// 문구를 쓰고 이미지를 정한다. `studied`면 상품을 조사해 찾은 사실도 근거로 쓴다. 연출 이미지를 껐으면 등록한 사진을 쓴다. 비교(`comparing`)가 끝나기를 기다리는 동안 이미지를 미리 그린다. `notes`는 사진을 지운 일을 알리는 말.
    func written<Copy: SellingCopy>(photos: [CGImage], info: ProductInfo, after comparing: Task<Prep, Error>, notes: [String], studied: Bool = false, fast: Bool = false, step: @escaping @MainActor (String) -> Void,
                                            ready: @escaping @Sendable (Copy) async -> Void = { _ in }, write: @escaping @Sendable () async throws -> Copy, fallback: (Copy) -> [String: Asset]) async throws -> (Copy, [String: Asset]) {
        var copy: Copy, images: [String: Asset]
        if enhance {
            (copy, images) = try await Studio.create(info: info, photos: photos, fast: fast, step: { text in Task { @MainActor in step(text) } }, after: {
                // 취소하면 비교가 끝나기를 기다리지 않고 함께 멈춘다.
                let market = try await withTaskCancellationHandler { try await comparing.value } onCancel: { comparing.cancel() }.market
                return studied ? info.told(market) : nil
            }, ready: ready, write: write)
        } else {
            step("이 상품만의 디자인과 문구를 정하고 있어요")
            copy = try await WorkLog.step("디자인과 문구", write)
            step("문구가 사실과 맞는지 확인하고 있어요")
            copy = try await WorkLog.step("문구 사실 확인") { [copy] in try await copy.checked(info: info, photos: photos) }
            images = fallback(copy)
        }
        copy.checkItems = try await comparing.value.notes + notes + copy.checkItems
        return (copy, images)
    }

    private func prepKey(_ photos: [Photo], _ info: ProductInfo) -> String { photos.map(\.digest).joined() + "|" + info.name + "|" + info.features }

    /// 비교 결과를 지워서 다음에 새로 비교하게 한다.
    func resetPrep() {
        prep.map { MarketStore.remove($0.key) }
        prep = nil
    }
}
