import SwiftUI

/// 상세페이지의 스크롤. 미리보기와 편집을 오가도 보던 자리를 지키고,
/// 끌어서 고르다가 화면 끝에 닿으면 페이지를 이어서 넘긴다.
@MainActor
final class PageScroll {
    fileprivate(set) weak var view: NSView?
    fileprivate var place: CGFloat = 0
    private var timer: Timer?
    /// 보이는 화면 안에서 마우스가 있는 높이.
    private var pointer: CGFloat = 0
    private var moved: (CGFloat) -> Void = { _ in }
    private static let edge: CGFloat = 28

    func follow(_ y: CGFloat, _ moved: @escaping (CGFloat) -> Void) {
        guard let clip = view?.enclosingScrollView?.contentView else { return }
        (pointer, self.moved) = (y - clip.bounds.minY, moved)
        guard speed(clip.bounds.height) != 0 else { return stop() }
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() { timer?.invalidate(); timer = nil }

    /// 끝에서 멀리 벗어날수록 빨리 넘긴다.
    private func speed(_ height: CGFloat) -> CGFloat {
        let over = pointer < Self.edge ? pointer - Self.edge : max(0, pointer - (height - Self.edge))
        return min(30, max(-30, over * 0.4))
    }

    private func tick() {
        guard let scroll = view?.enclosingScrollView, let page = scroll.documentView else { return stop() }
        let clip = scroll.contentView, last = max(0, page.frame.height - clip.bounds.height)
        let y = min(last, max(0, clip.bounds.minY + speed(clip.bounds.height)))
        guard y != clip.bounds.minY else { return }
        clip.scroll(to: NSPoint(x: clip.bounds.minX, y: y))
        scroll.reflectScrolledClipView(clip)
        moved(pointer + y)
    }

    fileprivate func keep(_ view: NSView) { if let clip = view.enclosingScrollView?.contentView { place = clip.bounds.minY } }

    fileprivate func restore(_ view: NSView) {
        guard place > 0, let scroll = view.enclosingScrollView, let page = scroll.documentView else { return }
        scroll.contentView.scroll(to: NSPoint(x: 0, y: min(place, max(0, page.frame.height - scroll.contentView.bounds.height))))
        scroll.reflectScrolledClipView(scroll.contentView)
    }
}

/// 스크롤되는 내용의 바탕에 깔아 그 스크롤을 찾는다.
struct ScrollFinder: NSViewRepresentable {
    let scroll: PageScroll
    func makeNSView(context: Context) -> NSView { let view = Finder(); view.scroll = scroll; scroll.view = view; return view }
    func updateNSView(_ view: NSView, context: Context) { scroll.view = view }

    private final class Finder: NSView {
        var scroll: PageScroll?
        override func viewWillMove(toWindow new: NSWindow?) { if new == nil, window != nil { scroll?.stop(); scroll?.keep(self) } }
        /// 크기가 정해진 다음에 옮긴다.
        override func viewDidMoveToWindow() { if window != nil { DispatchQueue.main.async { [weak self] in self.map { $0.scroll?.restore($0) } } } }
    }
}
