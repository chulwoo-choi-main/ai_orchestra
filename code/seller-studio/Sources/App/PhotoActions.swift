import AppKit
import UniformTypeIdentifiers

/// 상품 사진 넣기, 빼기, 순서 바꾸기.
extension AppModel {
    func pickPhotos() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        panel.message = "상품 사진을 골라 주세요. 여러 장을 한꺼번에 고를 수 있어요."
        panel.prompt = "추가"
        if panel.runModal() == .OK { add(panel.urls) }
    }

    func add(_ urls: [URL]) {
        var late = false
        let files = urls.filter { url in
            // 영상을 사진 칸에 놓아도 숏폼의 참고영상으로 받는다.
            if UTType(filenameExtension: url.pathExtension)?.conforms(to: .movie) == true {
                if isWorking { late = true } else { setReference(url) }
                return false
            }
            return true
        }
        var lines = append(files) { Photo.load($0) }
        if late { lines.append("만드는 중에는 참고영상을 바꿀 수 없어요. 다 만든 뒤에 다시 넣어 주세요.") }
        notice = lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    // MARK: 찾은 상품 이미지

    func isAdded(_ image: ShopImage) -> Bool { photos.contains { $0.digest == image.digest } }

    /// 찾은 상품 이미지를 내려받지 않고 바로 상품 사진으로 올린다. 이미 올린 것은 건너뛴다.
    func add(_ images: [ShopImage]) {
        let lines = append(images.filter { !isAdded($0) }) { Photo.load($0.data) }
        notice = lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    func remove(_ image: ShopImage) { photos.removeAll { $0.digest == image.digest } }

    /// 넣지 못한 것이 있으면 까닭을 돌려준다.
    private func append<Item>(_ items: [Item], load: (Item) -> Photo?) -> [String] {
        var broken = 0, same = 0, over = 0
        for item in items {
            guard photos.count < Photo.maxCount else { over += 1; continue }
            guard let photo = load(item) else { broken += 1; continue }
            if photos.contains(where: { $0.digest == photo.digest }) { same += 1; continue }
            photos.append(photo)
        }
        var lines: [String] = []
        if broken > 0 { lines.append("사진이 아니거나 열 수 없는 파일 \(broken)개를 뺐어요.") }
        if same > 0 { lines.append("이미 추가한 사진 \(same)장을 뺐어요.") }
        if over > 0 { lines.append("사진은 \(Photo.maxCount)장까지 넣을 수 있어서 \(over)장을 뺐어요.") }
        return lines
    }

    func remove(_ photo: Photo) { photos.removeAll { $0.id == photo.id } }

    func move(_ id: UUID, to index: Int) {
        guard let from = photos.firstIndex(where: { $0.id == id }), photos.indices.contains(index), from != index else { return }
        photos.insert(photos.remove(at: from), at: index)
    }
}
