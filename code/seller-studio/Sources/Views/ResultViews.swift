import AVKit
import SwiftUI

/// 만든 영상을 보여 준다.
struct VideoView: NSViewRepresentable {
    let url: URL
    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .inline
        return view
    }
    func updateNSView(_ view: AVPlayerView, context: Context) {
        if (view.player?.currentItem?.asset as? AVURLAsset)?.url != url { view.player?.pause(); view.player = AVPlayer(url: url) }
    }
    static func dismantleNSView(_ view: AVPlayerView, coordinator: ()) { view.player?.pause() }
}

/// 저장된 이미지를 그대로 보여 준다. 미리보기와 결과물이 다를 일이 없다.
struct PageView: View {
    let url: URL
    let scroll: PageScroll
    var body: some View {
        GeometryReader { geo in
            if let image = NSImage(contentsOf: url) {
                ScrollView {
                    Image(nsImage: image).resizable().interpolation(.high)
                        .frame(width: geo.size.width, height: geo.size.width * image.size.height / image.size.width)
                        .accessibilityLabel("상세페이지 미리보기")
                        .background(ScrollFinder(scroll: scroll))
                }
                .id(url)
            }
        }
    }
}
