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
        // 브라우저에서 끌어온 이미지는 파일이 아니라 웹 주소로 온다.
        if let link = urls.first(where: { !$0.isFileURL }) { addFromWeb(link); return }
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

    /// 브라우저에서 [이미지 복사]한 것이나 Finder에서 복사한 사진을 넣는다.
    func pastePhoto() {
        let board = NSPasteboard.general
        if let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !files.isEmpty { add(files); return }
        if let data = board.data(forType: .png) ?? board.data(forType: .tiff) { addPicture(data); return }
        if let text = board.string(forType: .string)?.trimmed, let link = URL(string: text), ShopPage.isPublic(link) { addFromWeb(link); return }
        notice = "복사한 이미지가 없어요. 브라우저에서 이미지를 오른쪽 클릭하고 [이미지 복사]를 고른 뒤 다시 눌러 주세요."
    }

    private func addPicture(_ data: Data) {
        var lines = append([data]) { Photo.load($0) }
        if lines.isEmpty, let photo = photos.last, min(photo.image.width, photo.image.height) < 400 {
            lines = ["작은 이미지예요(\(photo.image.width) x \(photo.image.height)). 검색 결과를 눌러 크게 연 뒤 복사하면 더 또렷해요."]
        }
        notice = lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    private func addFromWeb(_ link: URL) {
        Task {
            if let data = await ShopPage.pictureData(link) { addPicture(data) }
            else { notice = "그 주소에서 이미지를 가져오지 못했어요. 이미지를 오른쪽 클릭하고 [이미지 복사]를 고른 뒤 [붙여넣기]를 눌러 주세요." }
        }
    }

    // MARK: 찾은 상품 이미지

    func isAdded(_ image: ShopImage) -> Bool { photos.contains { $0.digest == image.digest } }

    /// 찾은 상품 이미지를 내려받지 않고 바로 상품 사진으로 올린다. 이미 올린 것은 건너뛴다.
    func add(_ images: [ShopImage]) {
        let lines = append(images.filter { !isAdded($0) }) { Photo.load($0.data) }
        notice = lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    func remove(_ image: ShopImage) { photos.removeAll { $0.digest == image.digest } }

    // MARK: 만든 제품 이미지

    func isAdded(_ image: ShootImage) -> Bool { photos.contains { $0.digest == image.digest } }

    /// 만든 제품 이미지를 내려받지 않고 바로 상품 사진으로 올린다. 이미 올린 것은 건너뛴다.
    func add(_ images: [ShootImage]) {
        let lines = append(images.filter { !isAdded($0) }) { Photo(digest: $0.digest, image: $0.large, isMade: true) }
        notice = lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    func remove(_ image: ShootImage) { photos.removeAll { $0.digest == image.digest } }

    /// 넣지 못한 것이 있으면 까닭을 돌려준다.
    private func append<Item>(_ items: [Item], load: (Item) -> Photo?) -> [String] {
        var broken = 0, same = 0
        for item in items {
            guard let photo = load(item) else { broken += 1; continue }
            if photos.contains(where: { $0.digest == photo.digest }) { same += 1; continue }
            photos.append(photo)
        }
        var lines: [String] = []
        if broken > 0 { lines.append("사진이 아니거나 열 수 없는 파일 \(broken)개를 뺐어요.") }
        if same > 0 { lines.append("이미 추가한 사진 \(same)장을 뺐어요.") }
        return lines
    }

    func remove(_ photo: Photo) { photos.removeAll { $0.id == photo.id } }

    func move(_ id: UUID, to index: Int) {
        guard let from = photos.firstIndex(where: { $0.id == id }), photos.indices.contains(index), from != index else { return }
        photos.insert(photos.remove(at: from), at: index)
    }
}
