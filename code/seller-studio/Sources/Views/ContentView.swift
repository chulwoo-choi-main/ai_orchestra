import SwiftUI

struct ContentView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var installer = Installer.shared
    @State private var tab = 0

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                Sidebar(model: model)
                Divider()
                UsagePanel(board: model.usage, isBusy: model.isBusy)
            }
            .frame(width: 330)
            Divider()
            VStack(spacing: 16) {
                Picker("작업", selection: $tab) {
                    Text("숏폼 만들기").tag(0)
                    Text("상세페이지 만들기").tag(1)
                    Text("제품 이미지 만들기").tag(2)
                }
                .pickerStyle(.segmented).labelsHidden().controlSize(.large).frame(width: 510)
                switch tab {
                case 0: ShortsTab(model: model)
                case 1: DetailTab(model: model)
                default: ProductImageTab(model: model)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 1040, minHeight: 680)
        .background(QuitGuardView())
        .sheet(isPresented: $installer.isShown) { SetupView(installer: installer, board: model.usage) }
        .onAppear { installer.open() }
        .alert("파일 추가 안내", isPresented: .init(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) {
            Button("확인") {}
        } message: { Text(model.notice ?? "") }
    }
}
