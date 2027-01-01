import AppKit
import SwiftUI

/// 다운로드 폴더에 저장한다. 처음에는 맥이 폴더를 써도 되는지 물어볼 수 있어 화면을 멈추지 않고 저장한다.
@MainActor private func save(_ files: [@Sendable () -> (data: Data, ext: String)?], name: String) async throws -> [URL] {
    try await Task.detached {
        let ready = files.compactMap { $0() }
        guard ready.count == files.count else { throw AppError("이미지를 파일로 바꾸지 못했어요.") }
        return try Downloads.save(ready, name: name)
    }.value
}

struct SaveButton: View {
    let name: String, file: @Sendable () -> (data: Data, ext: String)?
    @State private var saved: URL?
    @State private var problem: String?
    var body: some View {
        Button(saved == nil ? "다운로드" : "저장했어요", systemImage: saved == nil ? "arrow.down.to.line" : "checkmark") {
            // 저장한 뒤에 누르면 파일이 있는 곳을 보여 준다.
            if let saved, FileManager.default.fileExists(atPath: saved.path) { NSWorkspace.shared.activateFileViewerSelecting([saved]); return }
            Task { do { saved = try await save([file], name: name).first } catch { problem = error.localizedDescription } }
        }
        .controlSize(.small).help(saved.map { "다운로드 폴더의 \($0.lastPathComponent) 보기" } ?? "다운로드 폴더에 저장")
        .alert("저장하지 못했어요", isPresented: .init(get: { problem != nil }, set: { if !$0 { problem = nil } })) { Button("확인") {} } message: { Text(problem ?? "") }
    }
}

/// 누르면 제품 사진으로 올리고, 다시 누르면 뺀다.
struct AddButton: View {
    let isAdded: Bool, add: () -> Void, remove: () -> Void
    var body: some View {
        Button(isAdded ? "올렸어요" : "바로 올리기", systemImage: isAdded ? "checkmark" : "plus", action: isAdded ? remove : add)
            .controlSize(.small).tint(isAdded ? .green : nil)
            .help(isAdded ? "다시 누르면 제품 사진에서 빼요" : "내려받지 않고 '제품 사진'에 바로 올려요")
    }
}

struct SaveBar<Extra: View>: View {
    let title: String, name: String, files: [@Sendable () -> (data: Data, ext: String)?]
    /// [모두 다운로드] 앞에 함께 놓을 버튼.
    @ViewBuilder var extra: Extra
    @State private var saved: [URL] = []
    @State private var isSaving = false
    @State private var problem: String?
    var body: some View {
        HStack(spacing: 10) {
            Text(title).font(.headline).lineLimit(1)
            Spacer()
            if let problem { Text(problem).font(.callout).foregroundStyle(.orange) }
            if !saved.isEmpty {
                Text("다운로드 폴더에 \(saved.count)장 저장했어요").font(.callout).foregroundStyle(.secondary)
                Button("폴더 열기") { NSWorkspace.shared.activateFileViewerSelecting(saved) }
            }
            extra
            Button("모두 다운로드", systemImage: "arrow.down.to.line") {
                isSaving = true
                Task {
                    do { (saved, problem) = (try await save(files, name: name), nil) } catch { problem = error.localizedDescription }
                    isSaving = false
                }
            }
            .disabled(files.isEmpty || isSaving)
        }
    }
}
