import SwiftUI

/// 2. 제품 사진을 올린다.
struct UploadSection: View {
    @ObservedObject var model: AppModel
    @State private var targeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(text: "2. 제품 사진 올리기", hint: "왼쪽 '상품 사진'과 같은 사진이에요")
            HStack(spacing: 10) {
                if model.photos.isEmpty {
                    Text("사진을 여기에 끌어다 놓거나 버튼을 눌러 주세요.").foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                } else {
                    Flow(spacing: 10) {
                        ForEach(model.photos) { photo in
                            Tile(image: model.picture(photo)).frame(width: 64, height: 64)
                                .overlay(alignment: .topTrailing) {
                                    Button { model.remove(photo) } label: {
                                        Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(.white, .black.opacity(0.7))
                                    }
                                    .buttonStyle(.plain).padding(3).accessibilityLabel("사진 삭제").help("삭제")
                                }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                VStack(alignment: .trailing, spacing: 8) {
                    Button("사진 올리기", systemImage: "plus", action: model.pickPhotos)
                    Button("붙여넣기", systemImage: "doc.on.clipboard", action: model.pastePhoto).help("브라우저에서 [이미지 복사]한 이미지를 제품 사진에 넣어요")
                }
                .disabled(model.photos.count >= Photo.maxCount).fixedSize()
            }
            .padding(12).frame(minHeight: 88)
            .background(RoundedRectangle(cornerRadius: 8).fill(targeted ? Color.accentColor.opacity(0.12) : .clear))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.secondary.opacity(0.5), style: .init(lineWidth: 1, dash: [5])))
            .dropDestination(for: URL.self) { urls, _ in model.add(urls); return true } isTargeted: { targeted = $0 }
        }
    }
}
