import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillFinishLaunching(_ notification: Notification) { AppModel.shared.openDraft() }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply { QuitGuard.shared.allowsQuit() ? .terminateNow : .terminateCancel }

    /// 설치하던 것은 멈춘다. 받은 것은 남아 있어 다음에 켜면 이어서 받는다.
    func applicationWillTerminate(_ notification: Notification) {
        DraftStore.saveNow(AppModel.shared.photos, AppModel.shared.info)
        Installer.shared.stop()
    }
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
