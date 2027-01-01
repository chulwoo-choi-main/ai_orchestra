import SwiftUI

/// 4. 만드는 동안의 진행 상황과 만든 이미지.
struct ShootResults: View {
    @ObservedObject var model: AppModel
    @State private var large: ShootImage?
    private var run: MakingRun { model.shootRun }
    /// 내려받는 파일의 이름.
    private var name: String { model.info.name.trimmed.isEmpty ? "제품 이미지" : model.info.name.trimmed }

    var body: some View {
        switch run.phase {
        case .idle: EmptyView()
        case .working(let text, _): WorkingRow(text: text, start: run.start, log: run.log, cancel: run.cancel)
        case .failed(let reason, let canLogin):
            VStack(alignment: .leading, spacing: 10) {
                Label(reason, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                HStack {
                    if canLogin { Button("클로드 로그인", action: Assistant.openLogin) }
                    Button("다시 시도", action: model.makeShoot).disabled(model.shootBlocker != nil)
                }
                LiveSteps(log: run.log)
            }
        case .done:
            if let shoot = model.shoot {
                done(shoot).sheet(item: $large) { LargeImage(image: $0, name: name) }
            }
        }
    }

    private func done(_ shoot: PhotoShoot.Result) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(text: "4. 만든 이미지", hint: run.took.map { "걸린 시간 \(clock(max(1, $0)))" } ?? "")
            SaveBar(title: "\(shoot.images.count)장", name: name, files: shoot.images.map { one in { one.file } }) {
                let isAdded = shoot.images.allSatisfy(model.isAdded)
                Button(isAdded ? "모두 올렸어요" : "모두 바로 올리기", systemImage: isAdded ? "checkmark" : "plus") { model.add(shoot.images) }
                    .disabled(isAdded).help("내려받지 않고 '상품 사진'에 모두 올려요. 숏폼과 상세페이지에 바로 쓸 수 있어요.")
            }
            .id(shoot.folder)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 190, maximum: 260), spacing: 12)], alignment: .leading, spacing: 16) {
                ForEach(shoot.images) { one in
                    VStack(spacing: 8) {
                        Button { large = one } label: { Tile(image: one.image) }.buttonStyle(.plain).accessibilityLabel("\(one.name) 이미지 크게 보기").help("크게 보기")
                        Text(one.name).font(.callout).frame(maxWidth: .infinity, alignment: .leading)
                        HStack(spacing: 6) {
                            AddButton(isAdded: model.isAdded(one), add: { model.add([one]) }, remove: { model.remove(one) })
                            SaveButton(name: name) { one.file }
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
            StepSummary(steps: run.steps)
            CheckList(items: shoot.notes + ["AI로 만든 이미지예요. 실제 상품과 색, 모양, 글자가 같은지 확인해 주세요."])
        }
    }
}

private struct LargeImage: View {
    let image: ShootImage, name: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 14) {
            Image(decorative: image.image, scale: 1).resizable().scaledToFit().frame(width: 620, height: 620).clipShape(RoundedRectangle(cornerRadius: 6))
            HStack {
                Text(image.name).font(.headline)
                Spacer()
                SaveButton(name: name) { image.file }.controlSize(.regular)
                Button("닫기") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
    }
}
