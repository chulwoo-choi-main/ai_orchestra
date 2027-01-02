import Foundation

/// 등록한 사진을 숏폼과 상세페이지에 한 장도 빠짐없이 넣는다.
enum PhotoUse {
    /// AI에게 사진을 어떻게 나눌지 알려 주는 말. 구성안과 문구가 함께 쓴다.
    static func rule(_ count: Int) -> String {
        """
        \(count > Settings.aiMaxPhotos ? "등록 사진은 \(count)장이고 1번부터 \(Settings.aiMaxPhotos)번까지만 첨부했습니다. 나머지는 프로그램이 넣으니 첨부한 사진만 나눕니다." : "첨부한 등록 사진은 1번부터 \(count)번까지입니다.") 한 장도 빠뜨리지 않고 모두, 사진 그대로 보여 줍니다. 같은 사진을 두 번 쓰지 않습니다.
          - 먼저 사진끼리의 관계를 읽습니다. 표정이나 모양이 바뀜, 변신, 접기와 펴기, 켜기 전과 후, 재료에서 조리를 거쳐 완성, 쓰는 순서처럼 이어지는 과정이면 등록한 순서와 상관없이 실제로 일어나는 순서로 붙여 놓습니다. 이것이 이 상품의 가장 큰 볼거리이므로 앞쪽에서 크게 보여 줍니다.
          - 함께 쓰는 문구는 그 사진에 실제로 보이는 모습과 맞아야 합니다.
        """
    }

    /// 없는 번호와 되풀이한 번호를 지운다.
    static func unique(_ lists: [[Int]], count: Int) -> [[Int]] {
        var seen = Set<Int>()
        return lists.map { $0.filter { (1...count).contains($0) && seen.insert($0).inserted } }
    }

    /// 숏폼에서 한 장면에 이어 보여 줄 사진 수. 사진이 장면보다 훨씬 많을 때만 이보다 많이 넣는다.
    static let perScene = 4

    /// 사람이 쓰는 영상에서는 AI가 빠뜨린 사진을 사람 장면에 넣지 않고, 등록 사진을 보여 주는 장면이나 마지막 장면에 모은다.
    static func gather(_ copy: inout ShortsCopy, count: Int) {
        var lists = unique(copy.scenes.map { $0.photos ?? [] }, count: count)
        for photo in 1...count where !lists.contains(where: { $0.contains(photo) }) {
            let i = lists.lastIndex { !$0.isEmpty && $0.count < perScene } ?? (lists[lists.count - 1].isEmpty ? lists.count - 1 : nil)
                ?? lists.indices.filter { !lists[$0].isEmpty }.min { lists[$0].count < lists[$1].count }
            if let i { lists[i].append(photo) }
        }
        for i in copy.scenes.indices { copy.scenes[i].photos = lists[i] }
    }

    /// AI가 빠뜨린 사진을 이웃한 사진이 있는 장면에 잇거나, 비어 있는 이미지 장면에 놓는다. 장면 수는 바꾸지 않는다.
    static func complete(_ copy: inout ShortsCopy, count: Int) {
        var lists = unique(copy.scenes.map { $0.photos ?? [] }, count: count)
        let pictured = copy.scenes.indices.filter { ShortsRenderer.imageLayouts[copy.scenes[$0].layout] != nil || !lists[$0].isEmpty }
        for photo in 1...count where !lists.contains(where: { $0.contains(photo) }) {
            let beside = pictured.first { lists[$0].contains(photo - 1) && lists[$0].count < perScene }
            // 쓰는 모습은 새로 그려야 하므로 남겨 둔다.
            let empty = pictured.first { $0 > 0 && lists[$0].isEmpty && copy.scenes[$0].does == nil }
            let least = pictured.min { lists[$0].count < lists[$1].count } ?? copy.scenes.count - 1
            let i = empty ?? beside ?? least
            if i == beside, let at = lists[i].firstIndex(of: photo - 1) { lists[i].insert(photo, at: at + 1) } else { lists[i].append(photo) }
        }
        for i in copy.scenes.indices {
            copy.scenes[i].photos = lists[i]
            if !lists[i].isEmpty, ShortsRenderer.imageLayouts[copy.scenes[i].layout] == nil { copy.scenes[i].layout = "card" }
        }
    }

    /// 새로 그릴 이미지가 `most`장을 넘으면, 첫 장면과 쓰는 모습을 남기고 뒤쪽부터 등록한 사진을 한 번 더 쓴다.
    static func limit(_ copy: inout ShortsCopy, to most: Int, count: Int) {
        let drawn = copy.shots.compactMap { Int($0.key) }
        let spare = drawn.filter { $0 > 0 }.reversed().sorted { copy.scenes[$0].does == nil && copy.scenes[$1].does != nil }
        for (n, i) in spare.prefix(max(0, drawn.count - most)).enumerated() {
            copy.scenes[i].photos = [n % count + 1]
            copy.scenes[i].visual = ""
        }
    }

    /// AI가 빠뜨린 사진을 상세페이지의 사진 모음 구역으로 덧붙인다.
    static func complete(_ copy: inout DetailCopy, count: Int) {
        var seen = Set<Int>()
        for i in copy.sections.indices {
            let old = copy.sections[i].photos ?? []
            // 사진과 장면의 짝이 어긋나지 않게, 쓸 수 없는 번호는 새로 그릴 자리(0)로 둔다.
            copy.sections[i].photos = copy.sections[i].scenes.indices.map { n in
                old.indices.contains(n) && (1...count).contains(old[n]) && seen.insert(old[n]).inserted ? old[n] : 0
            }
            for n in copy.sections[i].scenes.indices where copy.sections[i].photos?[n] == 0 && copy.sections[i].scenes[n] == registered { copy.sections[i].scenes[n] = CopyWriter.plainScene }
        }
        copy.sections = copy.sections.flatMap(pieces)
        let left = (1...count).filter { !seen.contains($0) }
        guard !left.isEmpty else { return }
        // 한 구역이 너무 길어지지 않게 나눈다. 구역마다 이미지 파일이 하나씩 나온다.
        let groups = stride(from: 0, to: left.count, by: perSection).map { Array(left[$0..<min($0 + perSection, left.count)]) }
        let sections = groups.enumerated().map { n, photos in
            DetailCopy.Section(layout: photos.count == 1 ? "frame" : "scenes", label: "", title: n == 0 ? "사진으로 *살펴보기*" : "사진 더 *살펴보기*", body: "", items: [], scenes: photos.map { _ in registered }, photos: photos)
        }
        let place = copy.sections.firstIndex { ["detail", "worn", "process"].contains($0.layout) }.map { $0 + 1 } ?? min(2, copy.sections.count)
        copy.sections.insert(contentsOf: sections, at: place)
    }

    /// AI가 한 구역에 몰아넣은 사진을 나눈다. 뒤 구역에는 제목만 짧게 단다.
    private static func pieces(_ section: DetailCopy.Section) -> [DetailCopy.Section] {
        guard section.scenes.count > perSection, DetailPage.photoLists.contains(section.layout) else { return [section] }
        return stride(from: 0, to: section.scenes.count, by: perSection).map { start in
            func part<T>(_ list: [T]) -> [T] { Array(list.dropFirst(start).prefix(perSection)) }
            var piece = section
            (piece.scenes, piece.items, piece.photos, piece.spots) = (part(section.scenes), part(section.items), section.photos.map(part), section.spots.map(part))
            if start > 0 { (piece.label, piece.title, piece.body) = ("", "사진 더 *살펴보기*", "") }
            return piece
        }
    }

    /// 상세페이지 구역 하나에 넣는 가장 많은 사진 수.
    static let perSection = 10

    /// 등록한 사진이 들어갈 자리의 장면 설명. 그리지 않으므로 뜻은 없다.
    static let registered = "registered photo"
}

extension ShortsCopy {
    /// 이미지의 열쇠. 한 장면에 등록한 사진이 여러 장이면 뒤 사진에 "+번호"가 붙는다.
    static func key(_ scene: Int, _ step: Int = 0) -> String { step == 0 ? "\(scene)" : "\(scene)+\(step)" }

    /// 등록한 사진을 정해진 장면에 놓는다.
    func placed(_ photos: [Asset]) -> [String: Asset] {
        Dictionary(uniqueKeysWithValues: scenes.enumerated().flatMap { i, s in
            (s.photos ?? []).enumerated().compactMap { n, p in photos.indices.contains(p - 1) ? (Self.key(i, n), photos[p - 1]) : nil }
        })
    }
}

extension DetailCopy {
    func placed(_ photos: [Asset]) -> [String: Asset] {
        var cut: [String: Asset] = [:]
        if let n = design.cut, photos.indices.contains(n - 1), let image = StageCut.image(photos[n - 1].image) { cut["cut"] = Asset(image: image, staged: false) }
        return cut.merging(sections.enumerated().flatMap { i, s in
            s.scenes.indices.compactMap { n in
                if let p = s.photos, p.indices.contains(n), photos.indices.contains(p[n] - 1) { return ("\(i)-\(n)", photos[p[n] - 1]) }
                guard let spots = s.spots, spots.indices.contains(n), let cut = spots[n].part.square(from: photos.map(\.image)) else { return nil }
                return ("\(i)-\(n)", Asset(image: cut, staged: false))
            }
        }) { a, _ in a }
    }
}
