import Foundation

extension AppModel {
    func makeDetail(_ source: Source) {
        guard !photos.isEmpty, !isBusy else { return }
        let photos = photos, info = info, width = pageWidth
        closePast()
        start(\.detailRun, hasResult: { self.detailFolder != nil }) { [self] step in
            let draft = marked(try await detailDraft(source, photos, info, step), photos)
            try Task.checkCancellation()
            step("상세페이지를 만들고 있어요")
            let folder = try await Maker.detail(copy: draft.copy, info: info, images: used(draft.images), market: draft.market, width: width)
            if source == .ai { DesignHistory.detail.add(draft.copy.signature) }
            (detailCopy, detailImages, detailFolder) = (draft.copy, draft.images, folder)
            closeDetailCut()
        }
    }

    private func detailDraft(_ source: Source, _ photos: [Photo], _ info: ProductInfo, _ step: @escaping Step) async throws -> Draft<DetailCopy> {
        switch source {
        case .ai: return try await newDetail(photos, info, step)
        case .basic:
            let copy = try CopyWriter.basicDetail(photos: photos.map(picture), info: info)
            return basic(copy, photos, images: Illustrator.fallback(copy, photos: real(photos)))
        case .edited:
            guard var copy = detailCopy else { throw CancellationError() }
            copy.checkItems = HealthFood.rechecked(copy.checkItems, text: CopyWriter.text(of: copy), info: info.told(prep?.market), name: copy.productName)
            return Draft(copy: copy, images: detailImages, market: prep?.market)
        }
    }

    /// 비교하는 동안 사진을 함께 살피고, 문구와 이미지를 만든다.
    private func newDetail(_ photos: [Photo], _ info: ProductInfo, _ step: @escaping Step) async throws -> Draft<DetailCopy> {
        async let cleaning = clean(photos, step: step)
        let comparing = Task { try await compare(photos, info, step: step) }
        defer { comparing.cancel() }
        let cleaned = try await cleaning
        try Task.checkCancellation()
        let pictures = photos.map(picture), recent = DesignHistory.detail.recent
        let write: @Sendable () async throws -> DetailCopy = { try await CopyWriter.detail(photos: pictures, info: info, market: comparing.value.market, recent: recent) }
        let (copy, images) = try await written(photos: pictures, info: info, after: comparing, notes: cleaned, studied: true, step: step, write: write) { Illustrator.fallback($0, photos: real(photos)) }
        return Draft(copy: copy, images: images, market: try await comparing.value.market)
    }
}
