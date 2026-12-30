import SwiftUI

/// 등록한 사진 하나. 눌러서 원본과 비교하고, 끌어서 순서를 바꾼다.
struct PhotoThumbnail: View {
    @ObservedObject var model: AppModel
    let photo: Photo, index: Int
    let compare: () -> Void

    var body: some View {
        Color.clear.frame(height: 90)
            .overlay { Image(decorative: model.picture(photo), scale: 1).resizable().scaledToFill() }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.secondary.opacity(0.25)))
            .overlay(alignment: .bottomLeading) {
                if index == 0 {
                    Text("대표").font(.caption.bold()).foregroundStyle(.white).padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(Color.black.opacity(0.75))).padding(5)
                }
            }
            .overlay(alignment: .topTrailing) {
                Button { model.remove(photo) } label: {
                    Image(systemName: "xmark.circle.fill").font(.title3).symbolRenderingMode(.palette).foregroundStyle(.white, .black.opacity(0.7))
                }
                .buttonStyle(.plain).padding(4).accessibilityLabel("사진 \(index + 1) 삭제").help("삭제")
            }
            .overlay(alignment: .bottomTrailing) {
                if model.tidy, model.cleaned[photo.digest]?.image != nil, !model.keepOriginal.contains(photo.digest) {
                    Text("지움").font(.caption.bold()).foregroundStyle(.white).padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(Color.accentColor)).padding(5)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { if model.cleaned[photo.digest] != nil { compare() } }
            .draggable(photo.id.uuidString)
            .dropDestination(for: String.self) { items, _ in
                guard let id = items.first.flatMap(UUID.init) else { return false }
                model.move(id, to: index)
                return true
            }
            .contextMenu {
                Button("대표 사진으로 쓰기") { model.move(photo.id, to: 0) }.disabled(index == 0)
                Button("앞으로 옮기기") { model.move(photo.id, to: index - 1) }.disabled(index == 0)
                Button("뒤로 옮기기") { model.move(photo.id, to: index + 1) }.disabled(index == model.photos.count - 1)
                Button("원본과 비교") { compare() }.disabled(model.cleaned[photo.digest] == nil)
                Divider()
                Button("삭제", role: .destructive) { model.remove(photo) }
            }
    }
}
