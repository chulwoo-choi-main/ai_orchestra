import AppKit

/// 숏폼이 구성을 따라 할 참고영상.
extension AppModel {
    func pickReference() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie]
        panel.message = "구성을 따라 할 영상을 하나 골라 주세요. \(Settings.referenceMaxSeconds)초까지 넣을 수 있어요."
        panel.prompt = "선택"
        if panel.runModal() == .OK, let url = panel.url { setReference(url) }
    }

    /// 장면이 바뀌는 곳을 찾아 둔다. 열 수 없으면 전에 넣은 영상을 그대로 둔다.
    func setReference(_ url: URL) {
        guard !isWorking else { return }
        referenceTask?.cancel()
        isReadingReference = true
        referenceTask = Task {
            do {
                let video = try await ReferenceVideo.load(url)
                guard !Task.isCancelled else { return }
                reference = video
            } catch {
                guard !Task.isCancelled else { return }
                notice = error.localizedDescription
            }
            isReadingReference = false
        }
    }

    func removeReference() {
        referenceTask?.cancel()
        isReadingReference = false
        reference = nil
    }
}
