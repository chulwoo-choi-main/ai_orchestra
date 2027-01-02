import CoreGraphics

/// 이미지 모델에 보낼 상품 모습. `color`는 한 가지 색 상품일 때만 있다.
/// `items`는 사진에 모양이 다른 상품이 여러 개 있을 때 하나하나의 모습과 자리다. `marked`는 사진에 번호표나 스티커가 붙어 있다는 뜻이다.
struct ProductLook: Sendable {
    let text: String; let color: RGB?
    var items: [Item] = [], marked = false

    struct Item: Sendable, Codable, Hashable { let text: String; let photo: Int; let box: CGRect }

    /// 글자가 인쇄된 상품이 통째로 잘 보이는 사진과 자리. 글자가 없는 상품이면 비어 있다.
    var prints: [Item] = []
    /// 글자가 인쇄된 상품인데, 올린 사진마다 다른 물건이 상품을 가리고 있는지. 가려진 부분은 지어낼 수 없어 만들지 못한다.
    var isCovered = false
    /// 글자가 인쇄되지 않은 것만 찍은 사진(봉지에서 꺼내 담은 음식)도 있는지.
    var hasPlain = false
    /// 위에서 내려다보고 찍은 컵인지. 사람 앞에 세워 그리면 손잡이가 두 개로 나오므로, 컵만 먼저 세워 그린다.
    var isFromAbove = false
    /// 얼굴이나 잔무늬가 많아 새로 그리면 꼭 어딘가 틀리는 상품인지. 피규어의 흉터나 눈동자 같은 것이다.
    var isIntricate = false
    /// `standing` 가운데 매달린 채 찍힌 인형. 오려 놓으면 조금 떠 보이므로, 새로 그린 것이 틀렸을 때만 오린 것을 쓴다.
    var hanging: Set<Item> = []
    /// 글자는 없지만 오려서 탁자에 놓아도 자연스러운 상품의 사진과 자리. 새로 그린 상품의 모양이 틀렸을 때 대신 쓴다.
    var standing: [Item] = []
    /// 자리마다 미리 오려서 검사까지 마친 상품. 잘못 오려진 자리는 없다.
    var cuts: [Item: PrintedProduct] = [:]
    /// 글자가 잘 보이는 상품인데 오려 낼 수 있는 사진이 한 장도 없는지.
    func cannotCut(in photos: [CGImage]) -> Bool { !prints.isEmpty && printed(in: photos).isEmpty }

    /// 온전히 오려지고 크게 찍힌 사진이 있으면 그보다 못한 것은 쓰지 않는다. 작은 것을 키우면 글자가 뭉개진다.
    func printed(in photos: [CGImage]) -> [PrintedProduct] {
        let cuts = prints.compactMap { cuts[$0] }, best = cuts.map(\.score).max() ?? 0
        let whole = cuts.filter { $0.score >= min(0.85, best - 0.02) }, side = min(whole.map(\.side).max() ?? 0, PrintedProduct.clearSide)
        let large = whole.filter { Double($0.side) >= Double(side) * 0.75 }, flat = large.filter { $0.footing > 0.93 }
        return flat.isEmpty ? large : flat
    }
    /// 사진에서 오린 상품. 여러 상품이 찍힌 사진이면 `items`의 어느 상품인지 함께 적는다. 작게 찍힌 상품은 키우면 뭉개지므로 뺀다.
    func cutouts(in photos: [CGImage]) -> [ShotPainter.Cutout] {
        standing.compactMap { one in
            let photo = photos[one.photo], side = max(one.box.width * CGFloat(photo.width), one.box.height * CGFloat(photo.height))
            guard items.isEmpty || side >= 300 else { return nil }
            return cuts[one].map { .init(item: items.isEmpty ? nil : one, product: $0, hangs: hanging.contains(one)) }
        }
    }

    /// 서로 다른 상품이 사진마다 따로 찍혔는지. 이런 사진을 함께 참고하면 특징이 섞여 없는 상품이 된다.
    var isApart: Bool { Set(items.map(\.photo)).count > 1 }

    /// 장면이 말하는 상품 하나와 그 장면을 고른다. 모두 나오는 장면이거나 고를 수 없으면 상품은 nil이다.
    /// `solo`는 상품 하나만 찍는 제품 이미지. 장면에 상품의 특징을 적지 않으므로 차례대로 고른다.
    func pick(_ scene: String, turn: Int, solo: Bool = false) -> (item: Item?, scene: String) {
        guard items.count > 1 else { return (nil, scene) }
        let single = marked || items.count > 3 || isApart
        // 필터도 차례대로 돌아가므로, 한 필터에 같은 상품만 나오지 않게 한 바퀴마다 하나씩 민다.
        if solo, single { return (items[(turn + turn / items.count) % items.count], scene) }
        let common: Set<String> = ["the", "same", "and", "with", "its", "one", "two", "each", "from", "for", "small", "face"]
        func words(_ s: String) -> [String] { s.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init).filter { $0.count > 2 && !common.contains($0) } }
        // 상품을 부르는 앞부분만 본다. 뒤에 나오는 장소와 소품의 색에 이끌리지 않게 한다.
        let named = Set(words(scene).prefix(9)), all = items.map { Set(words($0.text)) }
        // 여러 상품에 두루 나오는 낱말일수록 적게 친다.
        let scores = all.map { mine in mine.intersection(named).reduce(0.0) { sum, w in
            let n = all.filter { $0.contains(w) }.count
            return n * 2 > items.count ? sum : sum + 1 / Double(n)
        } }
        let group = scene.contains(#/(?i)\b(set|all|both|group|collection|several|together|two|three|line-?up|assortment)\b/#)
        // 사진에 스티커가 붙어 있거나 상품이 많으면 전체를 그릴 때 스티커가 장식이 되고 얼굴이 뭉개진다. 하나만 크게 보여 준다.
        if group { return single ? (items[turn % items.count], CopyWriter.plainScene) : (nil, scene) }
        if let best = scores.max(), best > 0 { return (items[scores.firstIndex(of: best)!], scene) }
        return single ? (items[turn % items.count], scene) : (nil, scene)
    }
}
