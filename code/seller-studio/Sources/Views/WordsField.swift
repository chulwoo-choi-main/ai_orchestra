import AppKit
import SwiftUI

/// 글을 적는 칸. SwiftUI의 칸은 페이지를 다시 그리는 동안 조합 중인 한글을 끊을 때가 있어 Mac 기본 칸을 쓴다.
struct WordsField: NSViewRepresentable {
    @Binding var words: String
    /// 칸이 나타나면 바로 적을 수 있게 커서를 옮긴다.
    let startsTyping: Bool

    func makeCoordinator() -> Writer { Writer($words) }

    func makeNSView(context: Context) -> NSScrollView {
        let view = Field(frame: .zero), scroll = NSScrollView()
        view.startsTyping = startsTyping
        view.string = words
        view.delegate = context.coordinator
        view.font = .preferredFont(forTextStyle: .body)
        (view.isRichText, view.allowsUndo, view.drawsBackground) = (false, true, false)
        (view.isAutomaticQuoteSubstitutionEnabled, view.isAutomaticDashSubstitutionEnabled, view.isAutomaticTextReplacementEnabled) = (false, false, false)
        (view.isVerticallyResizable, view.autoresizingMask) = (true, .width)
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        view.textContainer?.widthTracksTextView = true
        view.setAccessibilityLabel("글자 내용")
        (scroll.documentView, scroll.hasVerticalScroller, scroll.drawsBackground) = (view, true, false)
        return scroll
    }

    /// 되돌리기처럼 다른 곳에서 바뀐 글만 옮겨 적는다.
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.words = $words
        guard words != context.coordinator.last else { return }
        context.coordinator.last = words
        guard let view = scroll.documentView as? NSTextView, view.string != words else { return }
        if view.hasMarkedText() { view.inputContext?.discardMarkedText(); view.unmarkText() }
        view.string = words
    }

    final class Writer: NSObject, NSTextViewDelegate {
        var words: Binding<String>
        /// 이 칸이 마지막으로 적거나 받은 글. 이것과 다르면 다른 곳에서 바뀐 것이다.
        var last: String
        init(_ words: Binding<String>) { (self.words, last) = (words, words.wrappedValue) }
        func textDidChange(_ note: Notification) { (note.object as? NSTextView).map(send) }
        func send(_ view: NSTextView) {
            guard view.string != last else { return }
            last = view.string
            words.wrappedValue = last
        }
    }

    private final class Field: NSTextView {
        var startsTyping = false
        /// 조합 중인 글자도 바로 옮긴다. 그래야 마지막 글자가 빠지지 않는다.
        override func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
            super.setMarkedText(string, selectedRange: selectedRange, replacementRange: replacementRange)
            (delegate as? Writer)?.send(self)
        }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard startsTyping, window != nil else { return }
            startsTyping = false
            DispatchQueue.main.async { [weak self] in if let self { self.window?.makeFirstResponder(self) } }
        }
    }
}
