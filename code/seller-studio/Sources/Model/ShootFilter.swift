import Foundation

/// 제품 이미지의 필터. 새 필터는 case 한 줄, 묶음 목록에 하나, `detail`에 한 줄을 더하면 화면에도 저절로 나온다.
enum ShootFilter: String, CaseIterable, Codable, Sendable, Identifiable {
    // 장소
    case outdoor = "실외", indoor = "실내", cafe = "카페", studio = "스튜디오"
    case living = "거실", bedroom = "침실", kitchen = "주방", bathroom = "욕실", desk = "서재"
    case hotel = "호텔", forest = "숲", beach = "바다", camping = "캠핑", hanok = "한옥"
    // 생활 모습. 사람이 나오고 장소도 정해져 있다.
    case hike = "산행 중 먹기", walk = "산책 중 먹기", knee = "주방에서 무릎 짚기"
    // 사람
    case female = "여성", male = "남성"
    case teens = "10대", twenties = "20대", thirties = "30대", forties = "40대", fifties = "50대", sixties = "60대", seventies = "70대", eighties = "80대"
    // 분위기
    case luxury = "명품", dark = "어두운", bright = "화사한", warm = "따뜻한", minimal = "미니멀"
    case natural = "내추럴", vintage = "빈티지", pastel = "파스텔", vivid = "비비드", sunset = "노을"
    // 계절
    case spring = "봄", summer = "여름", autumn = "가을", winter = "겨울"
    // 행사
    case christmas = "크리스마스", party = "파티"

    var id: String { rawValue }

    static let places: [ShootFilter] = [.outdoor, .indoor, .cafe, .studio, .living, .bedroom, .kitchen, .bathroom, .desk, .hotel, .forest, .beach, .camping, .hanok]
    static let lives: [ShootFilter] = [.hike, .walk, .knee]
    static let sexes: [ShootFilter] = [.female, .male]
    static let ages: [ShootFilter] = [.teens, .twenties, .thirties, .forties, .fifties, .sixties, .seventies, .eighties]
    static let moods: [ShootFilter] = [.luxury, .dark, .bright, .warm, .minimal, .natural, .vintage, .pastel, .vivid, .sunset]
    static let seasons: [ShootFilter] = [.spring, .summer, .autumn, .winter]
    static let events: [ShootFilter] = [.christmas, .party]
    /// 화면에 보여 줄 묶음과 순서.
    static let groups: [(name: String, filters: [ShootFilter])] = [("장소", places), ("성별", sexes), ("연령대", ages), ("생활 모습", lives), ("분위기", moods), ("계절", seasons), ("행사", events)]

    /// 사람이 있어야 뜻이 있는 필터. 성별을 골라야 쓴다.
    var needsSex: Bool { Self.lives.contains(self) || Self.ages.contains(self) }
    static func hasPeople(_ chosen: Set<ShootFilter>) -> Bool { !chosen.isDisjoint(with: sexes) }
    /// 고른 것 가운데 실제로 쓰는 필터. 성별을 고르지 않으면 사람을 넣지 않으므로 연령대와 생활 모습은 뺀다.
    static func used(_ chosen: Set<ShootFilter>) -> Set<ShootFilter> { hasPeople(chosen) ? chosen : chosen.filter { !$0.needsSex } }

    /// `guide`는 AI에게 장면을 부탁할 때 쓰는 설명. `scenes`는 AI가 장면을 정하지 못했을 때 쓰는 장면.
    /// `touch`는 다른 필터의 장면에 이 분위기나 계절, 행사를 더하는 말이라 장소에는 없다.
    private var detail: (guide: String, scenes: [String], touch: String) {
        switch self {
        case .outdoor: ("공원 벤치, 테라스, 돌계단, 정원의 나무 탁자 같은 바깥. 부드러운 낮 자연광. 붐비는 거리와 간판은 쓰지 않음",
                        ["on a light stone ledge in a quiet green garden, softly blurred trees behind, soft even daylight", "on a clean wooden terrace table, softly blurred potted plants behind, gentle morning daylight", "on a wooden park bench, softly blurred lawn behind, soft even daylight"], "")
        case .indoor: ("햇빛이 드는 거실, 침실, 주방, 현관, 서재 같은 집 안",
                       ["on a light oak table in a bright living room, softly blurred beige sofa behind, soft window daylight", "on a clean kitchen counter beside a plain ceramic vase, soft morning daylight", "on a wooden shelf against a warm white wall, soft window daylight"], "")
        case .cafe: ("조용한 카페의 원목이나 대리석 탁자, 창가 자리. 배경은 사람 없이 부드럽게 흐림",
                     ["on a round white marble cafe table beside a plain white cup, softly blurred quiet cafe behind, soft window daylight", "on a wooden cafe table by a large window, softly blurred plants behind, soft daylight", "on a walnut cafe counter, softly blurred warm wall behind, soft even light"], "")
        case .studio: ("무늬 없는 단색 배경지나 단순한 받침대가 있는 촬영 스튜디오. 고른 조명. 소품은 거의 없음",
                       ["centered on a seamless light grey studio backdrop, soft even studio light, gentle shadow", "on a low round plaster podium in front of a plain warm beige studio wall, soft even studio light", "on a seamless off-white studio backdrop, soft light from the left, gentle shadow"], "")
        case .living: ("거실의 낮은 탁자, 소파 옆 협탁, 러그 위, 창가 수납장. 흐린 소파와 커튼",
                       ["on a low light oak coffee table in a tidy living room, softly blurred cream sofa behind, soft window daylight", "on a wooden side cabinet by a living room window, softly blurred linen curtain behind, soft daylight"], "")
        case .bedroom: ("정돈된 침실의 협탁, 화장대, 침대 발치의 긴 의자. 흐린 흰 이불과 린넨",
                        ["on a light wooden bedside table, softly blurred white bedding behind, soft morning daylight", "on a simple wooden bench at the foot of a neatly made bed, softly blurred linen behind, soft daylight"], "")
        case .kitchen: ("깨끗한 주방 조리대, 아일랜드 식탁, 원목 식탁. 흐린 타일 벽과 그릇 선반",
                        ["on a clean white stone kitchen counter, softly blurred plain tile wall behind, bright soft daylight", "on a wooden dining table, softly blurred kitchen shelves behind, soft morning daylight"], "")
        case .bathroom: ("밝고 물기 없는 욕실의 돌 세면대, 원목 선반, 욕조 옆 작은 탁자. 접은 흰 수건. 거울에 비친 모습은 쓰지 않음",
                         ["on a pale stone bathroom counter beside a folded white towel, softly blurred plain tile wall behind, soft daylight", "on a small wooden stool in a bright clean bathroom, softly blurred white bathtub behind, soft daylight"], "")
        case .desk: ("차분한 서재의 원목 책상, 책이 가득 꽂힌 책장. 덮은 책과 단순한 필기구. 화면과 글자는 보이지 않음",
                     ["on a tidy walnut desk beside one closed plain notebook, softly blurred bookshelf behind, soft window daylight", "on a wooden study shelf beside two plain closed books, plain warm wall behind, soft daylight"], "")
        case .hotel: ("조용한 고급 호텔 객실이나 로비의 돌 탁자, 창가 협탁. 흐린 긴 커튼과 단정한 가구. 상표와 안내판은 쓰지 않음",
                      ["on a round stone table in a calm elegant hotel suite, softly blurred tall curtains behind, soft window daylight", "on a smooth walnut console in a quiet hotel lounge, softly blurred cream armchair behind, soft even light"], "")
        case .forest: ("이끼 낀 바위, 나무 그루터기, 숲길 옆의 평평한 돌. 흐린 초록 나무와 나뭇잎 사이로 드는 부드러운 빛",
                       ["on a flat mossy rock in a quiet forest, softly blurred green trees behind, soft daylight through leaves", "on a clean tree stump in a forest clearing, softly blurred ferns behind, soft even daylight"], "")
        case .beach: ("마른 고운 모래, 바닷가의 평평한 바위, 바다가 보이는 나무 난간이나 탁자. 흐린 수평선. 상품은 물에 닿지 않음",
                      ["on smooth dry pale sand, softly blurred calm blue sea and horizon behind, soft bright daylight", "on a weathered wooden table on a seaside deck, softly blurred turquoise sea behind, soft daylight"], "")
        case .camping: ("캠핑장의 원목 접이식 탁자, 나무 상자, 담요. 흐린 천막과 나무. 불은 쓰지 않음",
                        ["on a low wooden camping table, softly blurred beige canvas tent and trees behind, soft daylight", "on a wooden crate with a folded wool blanket beside it, softly blurred campsite trees behind, soft afternoon daylight"], "")
        case .hanok: ("한국 전통 한옥의 툇마루나 대청마루, 낮은 소반. 뒤로 흰 벽, 밝은 소나무 기둥, 마당과 회색 기와지붕이 흐리게 보임. 일본식 다다미방처럼 보이지 않게 장면에 \"traditional Korean hanok\"과 \"grey curved tiled roof\"를 꼭 적음. 글씨와 병풍 그림은 쓰지 않음",
                      ["on the open wooden porch of a traditional Korean hanok, softly blurred courtyard and grey curved tiled roof behind, soft daylight", "on a low round Korean soban table on the wooden porch of a traditional Korean hanok, softly blurred white wall, pale pine pillars and grey curved tiled roof behind, soft daylight"], "")

        // 사람과 행동은 `ShootPerson`이 적는다. 장면에도 적으면 두 사람을 그린다.
        case .hike: ("산에 오르다 쉬는 자리. 사람은 등산복 차림에 작은 배낭을 멨고, 챙겨 온 상품을 꺼내 먹는 중. 평평한 바위나 나무 쉼터 탁자, 뒤로 흐린 능선과 나무. 절벽 끝처럼 위험한 곳은 쓰지 않음",
                     ["on a flat rock at a mountain trail rest spot, softly blurred green ridges behind, soft daylight", "on a wooden table at a mountain shelter, softly blurred pine trees behind, bright daylight"], "")
        case .walk: ("동네 공원이나 강변 산책로에서 가볍게 걷다 쉬는 중. 사람은 편한 운동복 차림이고, 챙겨 온 상품을 꺼내 먹는 중. 벤치나 낮은 나무 탁자, 뒤로 흐린 나무와 산책길. 등산 장비는 쓰지 않음",
                     ["on a wooden park bench beside a quiet walking path, softly blurred trees behind, soft morning daylight", "on a low wooden table by a riverside walking path, softly blurred grass and water behind, bright daylight"], "")
        case .knee: ("집 주방에서 평소처럼 일하다 무릎이 아파 멈춘 순간. 사람은 편한 집 옷 차림으로 의자에 앉아 굽힌 무릎을 두 손으로 감싸고 조금 찡그림. 아픈 무릎과 두 손이 모두 보임. 상품은 앞쪽 식탁에 놓여 있고 사람은 먹거나 들지 않음. 상처, 병원 도구, 무릎이 빨갛게 빛나는 표시는 쓰지 않음",
                     ["on a wooden kitchen table in the foreground, softly blurred bright home kitchen behind, soft daylight", "on a clean kitchen counter in the foreground, softly blurred bright home kitchen behind, soft daylight"], "")
        case .female, .male, .teens, .twenties, .thirties, .forties, .fifties, .sixties, .seventies, .eighties: ("", [], "")

        case .luxury: ("고급 부티크나 명품 화보 같은 분위기. 대리석, 황동, 짙은 원목, 벨벳 가운데 한두 가지와 차분하고 정돈된 조명. 실제 명품 상표, 로고, 무늬는 쓰지 않음",
                       ["on a polished dark green marble slab with one slim brushed brass tray behind it, elegant boutique setting, soft controlled light", "on a white marble plinth in front of a deep burgundy velvet curtain, elegant boutique setting, soft controlled light", "on a dark walnut table in front of a plain cream paneled wall with one thin brass line, soft controlled light"],
                       "with elegant marble and brushed brass details, refined boutique mood")
        case .dark: ("어둡고 깊은 배경에 상품 전체만 부드러운 정면 빛으로 또렷하게 비춤",
                     ["on a matte black stone surface in front of a deep charcoal background, soft even front light on the whole product", "on a dark walnut table in front of a nearly black wall, soft even front light on the whole product", "on a dark slate surface with deep soft shadows behind, soft even front light on the whole product"],
                     "the surroundings dark with deep soft shadows, soft even front light on the whole product")
        case .bright: ("흰색과 아주 밝은 색 위주로 환하고 산뜻함. 넉넉한 아침 햇빛과 옅은 그림자",
                       ["on a white table in front of a sheer white curtain, airy bright morning daylight, very soft shadow", "on a pale birch table against a clean white wall, one clear glass vase behind, airy bright daylight"],
                       "airy and fresh with white tones and plenty of bright morning daylight")
        case .warm: ("크림색, 베이지, 꿀빛 원목과 포근한 천. 아늑하고 부드러운 빛. 상품의 색까지 누렇게 물들이지 않음",
                     ["on a honey-toned wooden table with a folded cream knit blanket behind, cozy soft light", "on a beige linen cloth in front of a soft terracotta wall, cozy gentle daylight"],
                     "cozy with cream, beige and honey-toned wood, gentle soft light")
        case .minimal: ("소품 없이 넓은 여백과 단순한 면. 흰색, 회색, 베이지 가운데 한두 색만 씀",
                        ["on a plain white surface against a plain pale grey wall, no props, wide empty space, soft clean shadow", "on a simple square concrete block against a plain beige wall, no props, soft clean shadow"],
                        "minimal and uncluttered with no props, plain surfaces and wide empty space")
        case .natural: ("린넨, 라탄, 다듬지 않은 원목, 마른 풀, 초록 잎 같은 자연 소재와 자연광",
                        ["on a raw wooden board over natural linen, one green leafy branch softly blurred behind, soft daylight", "on a woven rattan tray against a plain clay wall, a few dried grasses softly blurred behind, soft daylight"],
                        "with natural linen, raw wood and a little greenery")
        case .vintage: ("오래 쓴 원목 가구, 색이 바랜 벽, 낡은 황동과 레이스 같은 옛 물건. 1970년대 느낌. 상품은 낡아 보이지 않게 함",
                        ["on an aged wooden dresser against a faded sage green wall, one old brass dish behind, soft window daylight", "on a worn leather trunk in front of a muted mustard wall, soft daylight"],
                        "with aged wood, muted retro colors and one small antique brass prop")
        case .pastel: ("옅은 분홍, 하늘, 연보라, 민트 가운데 한두 색의 단정한 면. 상품과 배경의 색이 겹치지 않게 함",
                       ["on a pale pink round podium in front of a soft sky blue backdrop, soft even light", "on a mint surface in front of a pale lavender backdrop, soft even light"],
                       "with soft pastel surfaces in one or two pale colors")
        case .vivid: ("노랑, 코발트, 주황, 초록 같은 또렷한 단색 면 한두 개. 상품이 돋보이는 색을 고름. 배경색이 상품에 물들지 않게 장면 끝에 \"neutral white front light on the product, no color cast on it\"를 꼭 적음",
                      ["on a glossy cobalt blue block in front of a bright yellow backdrop, neutral white front light on the product, no color cast on it", "on a coral orange surface in front of a vivid teal backdrop, neutral white front light on the product, no color cast on it"],
                      "with bold saturated solid-color surfaces behind the product, neutral white front light on the product, no color cast on it")
        case .sunset: ("해 질 무렵의 낮은 햇빛, 금빛과 옅은 분홍빛 배경, 길고 부드러운 그림자. 노을빛은 배경에만 있고 상품에는 물들지 않게 장면 끝에 \"neutral white front light on the product, no color cast on it\"를 꼭 적음",
                       ["on a smooth stone ledge at golden hour, softly blurred pink and gold sky behind, neutral white front light on the product, no color cast on it", "on a wooden table by a wide window at golden hour, softly blurred glowing sky behind, neutral white front light on the product, no color cast on it"],
                       "at golden hour with a softly glowing pink and gold background, neutral white front light on the product, no color cast on it")

        case .spring: ("봄. 벚꽃 가지, 작은 들꽃, 연둣빛 새잎과 맑은 빛",
                       ["on a pale wooden table with one blurred cherry blossom branch behind, fresh soft spring daylight", "on a light stone surface with small blurred wildflowers behind, fresh soft spring daylight"],
                       "in spring with softly blurred cherry blossoms and fresh pale green leaves")
        case .summer: ("여름. 짙은 초록 잎, 시원한 파랑과 흰색, 또렷한 햇빛과 잎 그림자",
                       ["on a white stone surface with crisp palm leaf shadows, clear blue background, bright summer daylight", "on a white wooden table with lush green leaves blurred behind, bright summer daylight"],
                       "in summer with lush green leaves and clear bright daylight")
        case .autumn: ("가을. 단풍잎 몇 장, 마른 갈대, 갈색과 주황빛 배경",
                       ["on a rustic wooden table with a few dry maple leaves, softly blurred orange autumn trees behind, soft daylight", "on a brown wool cloth with dried reeds blurred behind, soft autumn daylight"],
                       "in autumn with a few dry maple leaves and softly blurred orange foliage")
        case .winter: ("겨울. 눈 덮인 배경이나 흰 니트, 솔가지, 맑고 차분한 빛. 상품 위에는 눈이 쌓이지 않음",
                       ["on a clean wooden ledge, softly blurred snowy trees behind, clear soft winter daylight", "on a chunky white knit cloth with one blurred pine branch behind, soft winter daylight"],
                       "in winter with softly blurred snow or a pine branch, clear soft daylight")
        case .christmas: ("크리스마스. 흐린 전나무 가지, 빨강과 금색 구슬 장식, 무늬 없는 리본 상자 하나. 산타와 글자는 쓰지 않음",
                          ["on a wooden table with a softly blurred decorated Christmas tree behind, one plain red ornament beside it, soft bright light", "on a cream cloth with blurred fir branches and gold ornaments behind, soft bright light"],
                          "at Christmas with softly blurred fir branches and a few red and gold ornaments")
        case .party: ("생일이나 축하 파티. 흐린 풍선, 무늬 없는 선물 상자, 색종이 조각 조금. 글자와 촛불은 쓰지 않음",
                      ["on a white party table with softly blurred pastel balloons behind, a little confetti, bright soft light", "on a pale pink table beside one plain ribboned gift box, softly blurred balloons behind, bright soft light"],
                      "at a party with softly blurred plain balloons and a little confetti")
        }
    }

    /// 이미지 하나에 섞은 필터. 묶음마다 하나씩 들어간다.
    struct Mix: Hashable, Sendable {
        /// `place`에는 장소나 생활 모습이 들어간다.
        var place: ShootFilter?, mood: ShootFilter?, season: ShootFilter?, event: ShootFilter?, sex: ShootFilter?, age: ShootFilter?
        private var all: [ShootFilter] { [place, mood, season, event].compactMap { $0 } }
        var isDark: Bool { mood == .dark }
        /// 사람이 나올 이미지에 넣을 사람.
        var person: ShootPerson? { sex.map { ShootPerson(sex: $0, age: age ?? .forties, action: place.flatMap { ShootFilter.lives.contains($0) ? $0 : nil }) } }
        /// "겨울 어두운 카페", "60대 여성 산책 중 먹기"처럼 읽는 이름.
        var name: String { [season, event, mood, age, sex, place].compactMap { $0?.rawValue }.joined(separator: " ") }
        var guide: String { all.map { "\($0.rawValue): \($0.detail.guide)" }.joined(separator: " / ") }

        /// 앞의 필터에서 장면을 고르고 나머지 필터의 느낌을 더한다.
        func plain(_ turn: Int) -> String {
            let base = all.first ?? (person == nil ? .studio : .living), list = base.detail.scenes
            return (["The same product " + list[turn % list.count]] + all.dropFirst().map(\.detail.touch)).joined(separator: ", ")
        }
    }

    /// 고른 필터를 이미지마다 고르게 나눈다. 장수가 넉넉하면 고른 필터가 모두 한 번은 나오고, 짝은 한 바퀴 돌 때마다 바뀐다.
    static func mixes(_ filters: Set<ShootFilter>, count: Int) -> [Mix] {
        let chosen = used(filters)
        // 생활 모습에는 장소가 정해져 있어서 장소와 번갈아 쓴다.
        let places = (places + lives).filter(chosen.contains), sexes = sexes.filter(chosen.contains), ages = ages.filter(chosen.contains), moods = moods.filter(chosen.contains), seasons = seasons.filter(chosen.contains), events = events.filter(chosen.contains)
        guard !chosen.isEmpty else { return [] }
        func pick(_ list: [ShootFilter], _ i: Int, after others: Int...) -> ShootFilter? {
            guard !list.isEmpty else { return nil }
            // 두 묶음이 똑같이 되풀이되기 시작하면 하나씩 밀어 새로운 짝을 만든다.
            let shift = others.filter { $0 > 1 }.reduce(0) { $0 + i / lcm(list.count, $1) }
            return list[(i + shift) % list.count]
        }
        return (0..<max(0, count)).map { i in
            let place = pick(places, i)
            var mix = Mix(place: place, mood: pick(moods, i, after: places.count), season: pick(seasons, i, after: places.count, moods.count), event: pick(events, i, after: places.count, moods.count, seasons.count))
            // 사람은 성별을 골랐을 때만, 고른 성별로만 넣는다. 연령대를 고르지 않았으면 장면에 어울리는 나이로 정한다.
            if let sex = pick(sexes, i, after: places.count) {
                mix.sex = sex
                mix.age = pick(ages, i, after: places.count, sexes.count) ?? (place == .knee ? .sixties : .forties)
            }
            return mix
        }
    }

    /// 고른 필터가 모두 나오는 데 필요한 장수.
    static func needed(_ chosen: Set<ShootFilter>) -> Int { [places + lives, sexes, ages, moods, seasons, events].map { $0.filter(used(chosen).contains).count }.max() ?? 0 }

    private static func lcm(_ a: Int, _ b: Int) -> Int {
        var (x, y) = (a, b)
        while y > 0 { (x, y) = (y, x % y) }
        return a / x * b
    }
}
