import Foundation

/// 숏폼의 문구와 디자인을 정할 때 AI에 보내는 지시문과 답의 형식.
enum ShortsPrompt {
    /// 첫 장면에 쓸 수 있는 구성.
    static let openers = ["full", "bottom", "sticker", "split"]

    /// `outline`과 `board`는 둘 중 하나만 온다. 참고영상이 있으면 그 구성을, 없으면 구성안을 따르게 한다.
    static func text(photoCount: Int, info: ProductInfo, market: MarketReport?, recent: [String], outline: ReferenceOutline?, board: Storyboard?, fast: Bool = false, motion: Bool = true, live: Bool = false) -> String {
        base(photoCount, info, market, recent) + (outline.map(follow) ?? "") + (board.map(order) ?? "") + (fast ? quick(follows: outline != nil || live, motion: motion) : "") + (live ? LivePrompt.text(photoCount: photoCount, fast: fast, follows: outline != nil) : "")
    }

    private static func base(_ photoCount: Int, _ info: ProductInfo, _ market: MarketReport?, _ recent: [String]) -> String {
        let used = recent.isEmpty ? "" : "\n- 최근에 만든 디자인입니다. 첫 장면, 글씨 느낌, 움직임, 색, 장면 순서가 이것들과 확실히 달라야 합니다: \(recent.joined(separator: " / "))"
        // AI는 늘 비슷한 구성을 고르므로, 최근에 쓰지 않은 첫 장면 중 몇 가지만 무작위로 보여 준다.
        let openers = openers.filter { o in !recent.contains { $0.contains("첫 장면 \(o),") } }.shuffled().prefix(2)
        let featured = ShortsRenderer.layouts.shuffled().prefix(3)
        return CopyWriter.rules(photoCount, info, market) + """

        [만들 것] 유튜브 쇼츠와 인스타그램 릴스에 올릴 세로 광고 영상. 당신은 카피라이터이면서 영상 감독입니다.
        틀에 상품만 바꿔 넣은 영상이 아니라, 이 상품의 성격이 색, 글씨, 움직임에서 바로 느껴지게 만드세요.

        먼저 정할 것
        - plan: 판매자가 적은 사실마다 하나씩, 이어서 사진에 보이는 특징으로 한두 개. fact(사실), worry(그것이 없을 때 구매자가 겪는 구체적인 불편), change(이 상품을 쓰면 달라지는 점), moment(시간, 장소, 행동이 보이는 순간). 아래 문구는 모두 이 plan에서 뽑아 씁니다.

        디자인
        - design.concept: 이 상품만의 영상 콘셉트를 한 문장으로.
        - 색(#RRGGBB): background는 바탕, accent는 상품에서 뽑은 주인공 색, pop은 accent 옆에서 눈에 확 띄는 대비색. 세 색이 서로 뚜렷하게 구분되고 상품 사진 옆에 놓아도 어울려야 합니다. 형광색은 스포츠나 어린이 상품처럼 활기찬 상품에만 씁니다.
        - design.type: impact(아주 굵음: 활동적, 재미), elegant(가늘고 차분함: 고급, 감성), friendly(굵고 친근함: 귀여움, 생활), modern(담백함: 기술, 미니멀).
        - design.shape: sharp, soft, round 중 하나.
        - design.motion: bold(글자가 튀어나오고 빠르게 전환), playful(통통 튀고 흔들림), smooth(부드럽게 떠오름).\(used)

        장면
        - scenes: 보여 줄 내용이 있는 만큼 만듭니다. 보통 8~12개이고, 판매자가 적은 정보가 많으면 더 늘립니다. 모두 읽어 60초를 넘지 않게 합니다. 같은 말을 늘려 채우지 않습니다.
          실제 판매 영상처럼 이 순서로 이어지게 하되, 해당하는 사실이 없는 단계는 건너뜁니다.
          1) 멈추게 하는 한마디: 구매자가 겪는 구체적인 상황이나 고민 2) 상품 등장: 무엇인지 바로 알게 3) 특징마다 한두 장면: 무엇이 있고 그래서 어떻게 쓰는지 4) 실제로 쓰는 순간 두세 장면(시간, 장소, 행동이 서로 다르게) 5) 가까이 본 모습: 색, 모양, 마감 6) 이런 분께 7) 판매자가 적은 배송, 교환 혜택 8) 지금 살펴보자는 마무리
        - action: \(Storyboard.actionRule) use나 eat인 장면은 두세 개를 꼭 넣고, 이미지 장면으로 하며, visual에 그 행동을 하는 사람(adult)이나 손을 또렷이 씁니다. 동영상에서 사람은 숨 쉬고 눈을 깜빡이는 정도로만 움직이므로, 멈춰 있어도 행동이 한눈에 읽히는 순간을 고릅니다(먹는 장면: 한 입을 입 바로 앞에 들고 웃는 순간, 쓰는 장면: 이미 손에 쥐거나 메고 있는 순간). 손은 한두 개만, 손가락이 겹치거나 가리지 않게 단순하게 쥡니다.
        - layout: 이웃한 장면은 서로 다르게, 전체에서 4가지 이상. 첫 장면은 \(openers.joined(separator: " 또는 ")). 이번에는 \(featured.joined(separator: ", ")) 중 하나 이상을 꼭 넣습니다.
          이미지 장면: full(화면 가득한 사진, 위에 글자), bottom(화면 가득한 사진, 아래에 글자), sticker(화면 가득한 사진에 줄마다 붙는 스티커 글자), split(위는 사진, 아래는 색면과 글자), card(색 바탕에 사진 카드), circle(색 바탕에 동그란 사진)
          글자 장면: type(화면을 채우는 큰 한마디), band(큰 한마디와 흐르는 글자 띠). 글자 장면은 네 장면에 하나 이하. 마지막 장면은 이미지 장면으로 합니다.
        - photos: \(PhotoUse.rule(photoCount))
          - 이어지는 과정의 사진은 한 장면에 [2, 3]처럼 \(PhotoUse.perScene)장까지 함께 적습니다. 그 장면 안에서 동영상처럼 이어집니다. 과정이 길면 이웃한 장면으로 나눕니다. 서로 관계없는 사진은 장면을 나눕니다. 새로 그릴 장면과 글자 장면은 빈 배열입니다.
          - photos가 있는 장면은 이미지 장면으로 하고 visual은 빈 문자열로 둡니다.
        - visual: photos가 빈 이미지 장면은 새로 만들 이미지를 영어로 씁니다(이미지 모델이 영어를 가장 잘 따릅니다). 50단어 이내로 "The same <상품>"으로 시작합니다. 장면에는 상품의 색을 적지 않습니다. 첨부 사진에 없는 색, 종류, 구성품은 판매자가 적었어도 그리지 말고 글로만 알립니다. 저녁이나 밤 장면도 방 전체와 상품이 환히 보이게 "evening, room lit brightly by soft neutral white lamps"처럼 쓰고, dark, night, dim은 쓰지 않습니다. 글자 장면은 빈 문자열. 이미지 수에는 제한이 없습니다.
          - 그 장면의 자막과 음성이 말하는 내용을 눈으로 보여 주는 장면이어야 합니다. 소리를 꺼도 뜻이 통해야 합니다.
          - 장소, 빛, 구도, 거리, 소품, 움직임(바람, 햇살, 물방울 등 상품에 자연스러운 것. 김은 뜨거운 음식과 음료에만)을 구체적으로 씁니다. 장면마다 장소, 거리, 각도를 다르게 합니다.
          - 첨부 사진은 상품의 생김새를 알려 주는 참고 자료입니다. 첨부 사진의 배경이나 구도를 따라 하지 않습니다.
          - 상품은 첨부 사진에 보이는 면이 보이게 하고, 안 보이는 뒷면, 옆면, 안쪽, 펼치거나 연 모습은 쓰지 않습니다. 상품이 화면에 크게 나오게 합니다. 포장 상자에 그려진 인물이나 물건을 상자 밖의 실물로 그리지 않습니다.
          - 사진에 여러 종류가 함께 있으면 장면마다 하나만 골라 "The same <그 종류만의 색, 옷차림, 무늬> <상품>"으로 부르고, 함께 쓰는 문구도 그 종류에 맞춥니다. 여러 개를 섞으면 이미지 모델이 세상에 없는 상품을 그립니다. 번호표, 가격표, 스티커는 넣지 않습니다.
          - 손은 use와 eat 장면에서, 물건을 쥐거나 드는 단순한 동작 하나로. 손이 물건을 넣고 꺼내는 동작은 자주 뭉개지므로, 넣을 물건을 상품 바로 옆에 놓아 보여 줍니다. 침대나 책상처럼 큰 상품은 none 장면에서 펼친 책, 안경 같은 소품으로 쓰는 순간을 보여 줍니다. use 장면은 "worn by" "held by" "used by"와 a standing(또는 seated) adult, neck-down view로 상품을 원래 쓰임대로 쓰는 가만한 자세를 씁니다. eat 장면 가운데 하나는 "a smiling adult happily eating it, about to take a bite with chopsticks(또는 fork, spoon, hand), front view, the food large in front"처럼 맛있게 먹는 얼굴까지, 다른 하나는 "chopsticks lifting one bite above the dish"처럼 한 입 들어 올린 음식을 크게 씁니다. eat이 아닌 장면의 얼굴, 유명 장소, 다른 브랜드, 글자는 넣지 않습니다. 적지 않은 기능이나 구성품이 있는 것처럼 보이면 안 됩니다.
        - motions: 이미지 장면은 모두 진짜 동영상으로 움직입니다. 그 움직임을 영어로 씁니다. visual이나 사진이 첫 화면입니다. photos가 있으면 사진마다 하나씩 같은 순서로, 새로 그릴 장면은 하나만, 각각 35단어 이내로 씁니다. 글자 장면은 빈 배열.
          - 무엇이 어떻게 움직이는지 단순한 동작 하나를 또렷하게 씁니다. 음식: "red sauce bubbles gently, steam rises". 물건: "the bag sways gently in the breeze", "the lamp glows softly brighter".
          - 사람이나 손의 움직임은 쓰지 않습니다. 씹기, 베어 물기, 젓기, 누르기, 집기, 걷기는 손과 얼굴을 일그러뜨립니다. 사람이 있는 장면은 김, 빛, 흔들리는 물건처럼 둘레의 움직임만 씁니다. 사진에 없는 손이나 물건이 들어오게 하지도 않습니다.
          - 변화를 보여 주는 사진은 그 사진의 모습에서 무슨 일이 일어나는지 씁니다(예: ["the smiling plush face starts to turn", "the plush now wears sunglasses and tilts slightly"]).
          - 상품이 스스로 모양을 바꾸거나 돌거나 날아다니지 않습니다. 사진으로 변화를 보여 준 상품만 변합니다. 카메라를 돌리거나 빠르게 움직이지 않습니다. 장면마다 다른 동작을 씁니다.

        문구
        - caption: 화면에 크게 나오는 자막. 공백 포함 6~18자. 짧은 광고 카피체로, 강조할 낱말 하나를 *별표*로 감쌉니다. 숫자는 350ml처럼 숫자와 단위로 씁니다. 이모지와 해시태그 금지.
        - detail: 자막 아래 작은 글. 공백 포함 26자 이내. 크기, 용량, 구성, 배송 조건처럼 판매자가 적은 구체적인 사실이나 쓰는 상황을 씁니다. 자막과 같은 말이면 빈 문자열. 절반 이상의 장면에 넣습니다. 별표는 쓰지 않습니다.
        - label: 자막 위 작은 말, 8자 이내. 필요한 장면에만 쓰고 나머지는 빈 문자열.
        - narration: 성우가 읽을 말. 공백 포함 18~42자, 한 장면에 한 문장. 구매자가 새로 알게 되는 내용이 문장마다 하나씩 있어야 합니다.
          - 사람이 실제로 소리 내어 말할 때처럼 앞뒤가 이어지는 완성된 문장 하나로 씁니다. 낱말을 쉼표로 토막 내지 않고, 쉼표는 한 번까지만 씁니다.
          - 부드러운 해요체로 씁니다. 자막은 짧은 카피, 음성은 차분한 광고 내레이션입니다. 예: "헤드보드 조명을 켜면 잠들기 전 시간이 한결 느긋해져요.", "오늘 밤부터 편하게 쉬어 보세요."
          - 느낌표는 쓰지 않습니다. 숫자와 영어는 소리 나는 대로 한글로 씁니다(예: 3,000원 → 삼천 원, SS → 슈퍼싱글). 읽기 어려운 상품명은 한 번만 부릅니다.
          - 장면마다 말끝을 다르게 하고, 자막을 그대로 반복하지 않습니다. 이어서 읽으면 하나의 이야기가 되어야 합니다.
        - productEnglish: 이미지 모델에 보낼 상품 설명. 상품의 종류, 색, 재질, 모양, 부품을 사진에 보이는 대로 영어 40단어 이내로 씁니다. 상품이 한 가지 색이면 색 이름을 적지 말고 "in exactly the same color as the reference image"라고 씁니다(색 이름을 적으면 이미지 모델이 사진과 다른 색으로 그립니다). 부품마다 색이 다르면 부품별로 짙고 옅은 정도까지 적습니다(예: "very dark walnut brown", 그냥 "wood-tone"은 안 됨). 배경, 소품, 종이, 가격표, 번호표는 빼세요.
        - youtubeTitle: 40자 이내, 상품 종류와 가장 큰 장점이 보이게. youtubeDescription: 숫자는 한글로 풀지 않고 24cm, 3,000원처럼 그대로 쓰고, 4~6문장으로 특징, 쓰는 상황, 판매자가 적은 배송 조건을 정리합니다. instagramCaption: 첫 줄은 눈길을 끄는 한마디, 이어서 특징을 줄마다 하나씩. hashtags: 5~8개, # 없이.
        """
    }

    /// 참고영상의 구성을 그대로 따르게 하는 말.
    private static func follow(_ outline: ReferenceOutline) -> String {
        return """


        [참고영상을 따르기] 이 규칙은 위의 장면 수, 순서, layout, 글자 수, 음성 규칙보다 먼저입니다.
        판매자가 고른 참고영상과 같은 구성으로 만듭니다. 분위기: \(outline.mood)
        \(outline.table)
        - scenes는 위 표와 똑같이 \(outline.scenes.count)개를 같은 순서로 씁니다. 합치거나 나누거나 더하지 않습니다. layout과 화면은 표의 것을 그대로 옮깁니다.
        - caption, detail, narration은 표의 역할과 화면에 맞게 이 상품의 이야기로 새로 씁니다. 참고영상의 문구, 상품명, 가격, 혜택은 옮기지 않습니다. 역할에 맞는 사실을 판매자가 적지 않았으면 사진에 보이는 특징이나 쓰는 순간으로 채웁니다.
        - 2초보다 짧은 장면의 detail과 label은 빈 문자열로 둡니다. 음성이 빈 문자열인 장면은 앞 장면의 문장이 계속 들리므로 자막이 그 문장과 어울리게 합니다.
        - photos는 표의 화면과 가장 비슷한 이미지 장면에 나눠 넣습니다. 이어지는 과정의 사진은 이웃한 장면에 순서대로 놓습니다. 장면이 모자라면 한 장면에 여러 장을 적습니다. 문구는 그 사진에 맞춥니다.
        - design의 글씨 느낌과 움직임은 참고영상의 분위기에 맞추고, 색은 이 상품에 어울리게 고릅니다.
        """
    }

    /// 먼저 잡은 구성안을 따르게 하는 말.
    private static func order(_ board: Storyboard) -> String {
        return """


        [구성안] 비슷한 상품과 영상을 비교해 먼저 잡은 구성입니다. 위의 장면 순서보다 이 순서를 따르고, 장면 수와 action, photos를 그대로 지킵니다. 문구는 옮겨 적지 말고 광고답게 새로 쓰며, 사실은 판매자가 적은 것만 씁니다.
        살 사람: \(board.buyer)
        이야기: \(board.idea)
        \(board.table)
        """
    }

    /// 빨리 만들 때 새로 그릴 이미지를 줄이는 말. 참고영상을 따를 때는 장면을 바꾸지 않는다.
    private static func quick(follows: Bool, motion: Bool) -> String {
        let scenes = follows ? "" : """

        - 장면은 6~8개로 합니다. visual을 써서 새로 그리는 이미지 장면은 \(Settings.fastImages)개까지입니다. 나머지는 등록한 사진과 글자 장면으로 합니다.
        - 새로 그리는 장면 가운데 하나나 둘은 action이 use나 eat인, 사람이 상품을 쓰거나 먹는 장면입니다.
        """
        let still = motion ? "" : """

        - 이미지는 움직이지 않습니다. motions는 모두 빈 배열로 둡니다.
        """
        guard !still.isEmpty || !scenes.isEmpty else { return "" }
        return """


        [빠르게 만들기] 이 규칙은 위의 규칙보다 먼저입니다.\(still)\(scenes)
        """
    }

    /// `live`는 사람이 쓰는 영상이라 나올 사람과 동작도 함께 받는다.
    static func schema(live: Bool = false) -> String { Schema.object([
        ("productName", Schema.string),
        ("plan", Schema.array(Schema.object(["fact", "worry", "change", "moment"].map { ($0, Schema.string) }))),
        ("design", Schema.object([("concept", Schema.string), ("background", Schema.string), ("accent", Schema.string), ("pop", Schema.string),
                                  ("type", Schema.oneOf(["impact", "elegant", "friendly", "modern"])), ("shape", Schema.oneOf(["sharp", "soft", "round"])),
                                  ("motion", Schema.oneOf(["bold", "playful", "smooth"]))])),
        ("scenes", Schema.array(Schema.object([("layout", Schema.oneOf(ShortsRenderer.layouts)), ("label", Schema.string), ("caption", Schema.string), ("detail", Schema.string), ("narration", Schema.string), ("action", Schema.oneOf(["none", "use", "eat"])), ("photos", Schema.array(Schema.integer)), ("visual", Schema.string), ("motions", Schema.strings)] + (live ? LivePrompt.acts : [])))),
        ("productEnglish", Schema.string), ("youtubeTitle", Schema.string), ("youtubeDescription", Schema.string), ("instagramCaption", Schema.string),
        ("hashtags", Schema.strings), ("checkItems", Schema.strings),
    ] + (live ? LivePrompt.cast : [])) }
}
