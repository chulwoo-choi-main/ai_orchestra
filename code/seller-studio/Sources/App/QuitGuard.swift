import SwiftUI

/// 만드는 중에 끄거나 창을 닫으면 하던 일이 사라지므로 먼저 묻는다.
/// 창이 닫힌 뒤에는 되돌릴 수 없어서, 창의 delegate 앞에 서서 닫히기 전에 묻고 나머지 일은 원래 delegate에 그대로 넘긴다.
@MainActor
final class QuitGuard: NSObject, NSWindowDelegate {
    static let shared = QuitGuard()
    nonisolated(unsafe) private weak var original: NSWindowDelegate?
    /// 창을 닫을 때 이미 [끄기]를 골랐으면 앱이 꺼질 때 다시 묻지 않는다.
    private var agreed = false

    func watch(_ window: NSWindow) {
        guard window.delegate !== self else { return }
        original = window.delegate
        window.delegate = self
    }

    func allowsQuit() -> Bool {
        guard AppModel.shared.isBusy, !agreed else { return true }
        let alert = NSAlert()
        alert.messageText = "아직 만들고 있어요. 그래도 끌까요?"
        alert.informativeText = "지금 끄면 만들던 것은 저장되지 않아요. 사진과 상품 정보는 남아요."
        alert.addButton(withTitle: "계속 만들기")
        alert.addButton(withTitle: "끄기")
        agreed = alert.runModal() == .alertSecondButtonReturn
        return agreed
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool { allowsQuit() && original?.windowShouldClose?(sender) ?? true }

    nonisolated override func responds(to selector: Selector!) -> Bool { super.responds(to: selector) || original?.responds(to: selector) == true }
    nonisolated override func forwardingTarget(for selector: Selector!) -> Any? { original?.responds(to: selector) == true ? original : super.forwardingTarget(for: selector) }
}

/// 화면이 들어 있는 창을 찾아 `QuitGuard`에 알린다.
struct QuitGuardView: NSViewRepresentable {
    private final class Finder: NSView {
        override func viewDidMoveToWindow() { if let window { QuitGuard.shared.watch(window) } }
    }
    func makeNSView(context: Context) -> NSView { Finder() }
    func updateNSView(_ view: NSView, context: Context) {}
}
