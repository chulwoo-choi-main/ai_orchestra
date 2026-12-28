import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    /// 앱 아이콘에 사진을 끌어다 놓았을 때.
    func application(_ application: NSApplication, open urls: [URL]) { AppModel.shared.add(urls) }
}

struct SellerStudioApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    var body: some Scene {
        Window("셀러 스튜디오", id: "main") { ContentView(model: .shared) }
            .defaultSize(width: 1180, height: 780)
    }
}

if CommandLine.arguments.dropFirst().first == "--cli" {
    CommandLineTool.start()
} else {
    SellerStudioApp.main()
}
