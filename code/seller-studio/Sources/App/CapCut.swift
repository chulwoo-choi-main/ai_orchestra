import AppKit

/// 숏폼을 캡컷에서 이어서 편집하기. 캡컷은 다른 앱에서 영상을 바로 넘겨받는 공식 방법이 없어, 재료 폴더와 캡컷을 함께 연다.
enum CapCut {
    static var app: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: Settings.capcutID) }

    @MainActor
    static func open(_ folder: URL) {
        if let app { NSWorkspace.shared.openApplication(at: app, configuration: .init()) }
        NSWorkspace.shared.open(folder)
    }
}

extension AppModel {
    enum EditState: Equatable { case idle, saving(Double), saved, failed(String) }

    /// 재료를 저장한 뒤 캡컷과 폴더를 연다. 이미 저장했으면 바로 연다.
    func editInCapCut() {
        guard let parts = shortsParts, let folder = shortsFolder else { return }
        if case .saving = editState { return }
        editState = .saving(0)
        Task {
            do {
                let saved = try await parts.save(for: folder) { value in Task { @MainActor in if case .saving = self.editState { self.editState = .saving(value) } } }
                // 저장하는 사이에 새 숏폼이 나왔으면 화면을 바꾸지 않는다.
                guard folder == shortsFolder else { return }
                editState = .saved
                CapCut.open(saved)
            } catch { if folder == shortsFolder { editState = .failed(error.localizedDescription) } }
        }
    }
}
