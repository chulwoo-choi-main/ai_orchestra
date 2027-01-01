import Foundation

extension AppModel {
    /// 만들기를 누른 때의 재료와 설정. 만드는 동안 화면에서 바꿔도 달라지지 않는다.
    private struct ShortsOrder { let photos: [Photo], info: ProductInfo, voice: Voice?, music: Bool, motion: Bool, live: Bool, fast: Bool, reference: ReferenceVideo? }

    func makeShorts(_ source: Source) {
        guard !photos.isEmpty, !isBusy else { return }
        let order = ShortsOrder(photos: photos, info: info, voice: voice ? speaker : nil, music: music, motion: motion && source != .basic, live: live && motion && enhance && source == .ai, fast: fast, reference: reference)
        start(\.shortsRun, hasResult: { self.shortsFolder != nil }) { [self] step in
            var draft = marked(try await shortsDraft(source, order, step), order.photos)
            try Task.checkCancellation()
            shortsRun.show(order.voice != nil ? "광고 음성을 녹음하고 있어요" : "영상을 만들고 있어요", order.voice != nil ? nil : 0)
            let made = try await Maker.shorts(copy: draft.copy, info: order.info, images: used(draft.images), market: draft.market, voice: order.voice, music: order.music, motion: order.motion,
                                              step: { text in Task { @MainActor in step(text) } }) { value in Task { @MainActor in self.shortsRun.show("영상을 만들고 있어요", value) } }
            draft.copy.checkItems = made.notes + draft.copy.checkItems.filter { !$0.hasPrefix(Motion.mark) }
            (shortsCopy, shortsImages, shortsNotice, shortsFolder, shortsParts, editState) = (draft.copy, draft.images, made.notice, made.folder, made.parts, .idle)
            if source == .ai, !draft.copy.follows { DesignHistory.shorts.add(draft.copy.signature) }
        }
    }

    private func shortsDraft(_ source: Source, _ order: ShortsOrder, _ step: @escaping Step) async throws -> Draft<ShortsCopy> {
        switch source {
        case .ai: return try await newShorts(order, step)
        case .basic:
            var copy = CopyWriter.basicShorts(photos: order.photos.map(picture), info: order.info)
            if order.reference != nil { copy.checkItems.insert("AI 없이 만들어서 참고영상의 구성은 따르지 못했어요.", at: 0) }
            return basic(copy, order.photos, images: Studio.fallback(copy, photos: real(order.photos)))
        case .edited:
            guard var copy = shortsCopy else { throw CancellationError() }
            copy.checkItems = HealthFood.rechecked(copy.checkItems, text: CopyWriter.text(of: copy), info: order.info)
            return Draft(copy: copy, images: shortsImages, market: prep?.market)
        }
    }

    /// 비교, 사진 살피기, 참고영상 읽기를 함께 한 뒤 문구와 이미지를 만든다.
    private func newShorts(_ order: ShortsOrder, _ step: @escaping Step) async throws -> Draft<ShortsCopy> {
        let photos = order.photos, info = order.info, voice = order.voice, fast = order.fast, shown = photos.map(\.image)
        async let reading = order.reference.asyncMap { video in try await WorkLog.step("참고영상 구성 읽기") { try await ReferenceOutline.read(video, info: info, photos: shown) } }
        async let cleaning = clean(photos, step: step)
        let comparing = Task { try await compare(photos, info, search: !fast, step: step) }
        defer { comparing.cancel() }
        let cleaned = try await cleaning
        if order.reference != nil { step("참고영상의 장면과 구성을 읽고 있어요") }
        let outline = try await reading
        try Task.checkCancellation()
        let pictures = photos.map(picture), recent = outline == nil ? DesignHistory.shorts.recent : []
        let write: @Sendable () async throws -> ShortsCopy = { try await CopyWriter.shorts(photos: pictures, info: info, market: comparing.value.market, recent: recent, outline: outline, fast: fast, motion: order.motion, live: order.live) }
        let (copy, images) = try await written(photos: pictures, info: info, after: comparing, notes: cleaned, fast: fast, step: step, ready: { copy in if let voice { await copy.record(voice) } }, write: write) { Studio.fallback($0, photos: real(photos)) }
        return Draft(copy: copy, images: images, market: try await comparing.value.market)
    }
}
