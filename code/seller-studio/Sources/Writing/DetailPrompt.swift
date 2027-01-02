import Foundation

/// 상세페이지의 문구와 디자인을 정할 때 AI에 보내는 지시문과 답의 형식.
enum DetailPrompt {
    static func text(photoCount: Int, info: ProductInfo, market: MarketReport?, recent: [String], plan: DetailPlan, cuts: [Int]) -> String {
        let used = recent.isEmpty ? "" : "\n- 최근에 만든 디자인입니다. 첫 화면, 글씨 느낌, 색, 구역 순서가 이것들과 확실히 달라야 합니다: \(recent.joined(separator: " / "))"
        let formats = plan.formats.map { f in "  - \(f.id)(\(f.name)): \(f.fit)에 어울림. \(f.guide) 첫 화면(design.hero): \(f.hero(recent: recent, hasCut: !cuts.isEmpty)). 쓰지 않는 구성: \(f.avoid.joined(separator: ", "))." }.joined(separator: "\n")
        let featured = DetailPage.layouts.filter { !(DetailPage.strongLayouts + ["tiles", "point", "table", "worn", "detail", "size", "process", "compare", "number"] + plan.rest).contains($0) }.shuffled().prefix(3)
        return CopyWriter.rules(photoCount, info, market) + (market?.study?.summary ?? "") + """

        [만들 것] 이 상품만을 위한 상세페이지. 당신은 카피라이터이면서 아트 디렉터입니다.
        쿠팡과 네이버 스마트스토어에서 실제로 잘 팔리는 상품의 상세페이지처럼, 휴대폰으로 길게 내려 보며 궁금한 점이 하나씩 풀리고 사고 싶어지게 만드세요. 색과 글씨와 구성에서는 이 상품만의 성격이 느껴져야 합니다.
        구매자는 읽지 않고 훑습니다. 제목만 이어 읽어도 무엇이 왜 좋은지 알 수 있어야 하고, 한 구역에는 한 가지 이야기만 담습니다.

        가장 먼저: 이 상품의 힘이 어디에 있는지 정합니다
        - 상품 정보와 찾은 사실에서 구매자가 이 상품을 골라야 할 이유를 센 것부터 셋 뽑습니다. 원료와 함량, 기능성, 인증, 특허, 만드는 방법, 성능, 크기처럼 다른 상품이 그대로 쓸 수 없는 사실이 셉니다. [이 상품의 강점]이 있으면 그 순서를 따릅니다.
        - headline, highlights, 앞쪽 구역 세 개는 반드시 이 셋을 말합니다. 첫 화면만 보고도 무엇이 센 상품인지 알아야 합니다. 가장 센 사실 하나는 구역 두세 개에 걸쳐 숫자 → 뜻 → 쓰는 순간으로 깊게 풉니다.
        - 상품 정보와 찾은 사실은 장점이 되는 것이면 빠짐없이 페이지 어딘가에 씁니다. 숫자와 원료 이름은 적힌 그대로 쓰고, 어려운 말은 바로 옆에서 쉽게 풉니다(뜻을 모르면 풀지 않습니다). 효과를 짐작해 덧붙이지 않습니다.
        - 포장 상자의 색, 글씨, 그림, 뚜껑 모양은 살 이유가 아닙니다. 적힌 사실이 4개 이상이면 포장 이야기는 만들지 않거나 한 구역에서 짧게 끝냅니다.

        먼저 정할 것
        - plan: 판매자가 적은 사실마다 하나씩, 이어서 사진에 보이는 특징으로 한두 개. fact(사실), worry(그것이 없을 때 구매자가 겪는 구체적인 불편), change(이 상품을 쓰면 달라지는 점), moment(시간, 장소, 행동이 보이는 순간). 아래 문구는 모두 이 plan에서 뽑아 씁니다.
        - wear: 사람이 이 상품을 실제로 어떻게 몸에 지니거나 손에 드는지 영어 한 문장으로. 상품 종류에 맞게 씁니다. 예: 백팩은 "worn on an adult's back with both straps over the shoulders, seen from behind", 숄더백은 "hanging from one shoulder at the hip", 옷은 "worn on the upper body", 인형은 "hugged against the chest with both arms", 키링은 "clipped to the strap of a bag", 컵은 "held in both hands at chest height", 음식은 "eaten by a smiling adult with chopsticks"(또는 fork, spoon, hand). 침대, 가구, 가전처럼 지니거나 들지 않는 상품은 빈 문자열. 첨부 사진이 모두 글자가 인쇄된 포장(약이나 영양제 상자, 식품 봉지, 병, 화장품 튜브)인 상품도 빈 문자열이고, 이런 상품은 사진 속 모습 그대로 놓고 배경만 새로 그리므로 모든 장면과 사진 설명(items)을 사람과 손 없이 상품이 놓인 곳과 때로 씁니다.

        디자인
        - design.format: 페이지의 양식. 글자 크기, 자리, 바탕, 사진을 놓는 방법이 양식마다 모두 다릅니다. 아래에서 이 상품의 성격, 가장 센 사실, 공식·판매 페이지의 분위기에 가장 어울리는 것을 하나 골라 영어 이름을 적고, 어느 양식으로도 숫자와 사실을 크게 보여 줄 수 있으니 사실이 많다는 까닭만으로 고르지 말고 사는 사람의 기분과 상품의 분위기로 고릅니다. 문구의 길이와 말투와 구성까지 그 양식답게 만듭니다.
        \(formats)
        - design.concept: 이 상품만의 콘셉트를 한 문장으로.
        - 색(#RRGGBB): background는 흰색이거나 흰색에 아주 가까운 넓은 바탕, surface는 바탕과 살짝만 구분되는 옅은 보조 바탕, accent는 제목 강조와 단추에 쓰는 주인공 색 하나(흰 바탕 위 큰 글씨로 써도 또렷한 진하기), pop은 accent 옆에서 생동감을 주면서 상품 사진과도 어울리는 대비색(형광색은 활기찬 상품에만). \(plan.color) 노란색이나 연두색 상품의 색을 진하게 만들면 탁한 갈색이 되므로, 그런 색은 환한 그대로 pop에 두고 accent는 어울리는 다른 또렷한 색으로 정합니다. 무난한 크림색과 갈색 조합은 상품에 꼭 맞을 때만 씁니다.
        - design.type: impact(아주 굵고 큼: 활동적, 재미), elegant(작고 차분함: 고급, 감성), friendly(굵고 친근함: 귀여움, 생활), modern(가늘고 큼: 기술, 미니멀), cute(크고 통통함: 캐릭터, 인형, 어린이, 간식).
        - design.shape: sharp, soft, round 중 하나.
        - design.cut: 배경을 지워 쓸 등록 사진의 번호. \(cuts.isEmpty ? "쓸 수 있는 사진이 없으니 0" : "\(cuts.map(String.init).joined(separator: ", "))번 가운데 사람, 손, 소품, 덧쓴 글자 없이 상품만 온전히 나온 것. 없으면 0이고, 0이면 stage와 around를 쓰지 않습니다").
        - design.hero: 고른 양식에 적힌 첫 화면. stage는 배경을 지운 상품을 색 바탕에 크게 세웁니다.\(used)

        문구
        - 구매자가 실제로 궁금해하는 것을 구체적으로 씁니다. "하루를 놓다" 같은 뜻이 흐린 시적인 말 대신, 무엇이 있고 그래서 언제 어떻게 쓰는지 알 수 있는 말을 씁니다. 제목은 짧은 광고 카피체, 본문은 친근한 해요체입니다.
        - headline: 8~20자. 상품의 가장 큰 장점이나 구매자의 고민이 바로 보이는 한마디. subheadline: 40자 이내, 상품 종류가 드러나게.
        - 제목(headline과 모든 title) 쓰는 법: 앞말은 상황이나 조건, 뒷말은 핵심으로 짜고, 핵심 2~10자를 *별표*로 감쌉니다. 제목마다 꼭 한 번. 별표 부분만 굵은 강조색으로 보이므로 그 말만 봐도 장점이 떠올라야 합니다. 예(우산): "가방에 쏙, *230g*", "젖은 우산도 *3초면* 접혀요".
          제목 모양을 한 가지로 되풀이하지 말고 섞습니다: 수치를 앞세움, 불편을 묻는 질문, "~해도 ~해요"(걱정을 뒤집음), "~없이 ~"(번거로움을 뺌), 쓰는 순간, 짧은 단정. "디자인", "소재", "특징" 같은 이름표만으로 제목을 쓰지 않습니다.
        - highlights: 첫 화면 바로 아래에 놓을 확인된 장점 3~4개. 각 12자 이내(예: 무료배송, 헤드보드 조명). 가장 센 사실을 숫자와 함께 먼저 쓰고, 모자라면 사진에 보이는 색과 모양을 씁니다.
        - sections: 개수 제한이 없습니다. 판매자가 적은 정보가 적으면 9~12개, 많으면 13~18개입니다. plan의 항목마다 이미지가 있는 구역을 하나 이상 만들고, 쓰는 순간은 서로 다른 사진 3장 이상으로 보여 줍니다. 쓸 사실이 없는 구역은 만들지 않습니다. 같은 말을 되풀이해 길이를 채우지 않습니다.
          \(plan.text)
          - 순서가 어떻든 다음은 빠뜨리지 않습니다: (가) 상품 자체(detail, 글자가 인쇄된 포장이고 적힌 사실이 4개 이상이면 만들지 않아도 됩니다): 첫 사진은 전체 모습, 나머지 2~4장은 얼굴, 앞면, 주머니, 끈, 무늬, 마감처럼 첨부 사진에 보이는 부분을 하나씩. 그 부분은 spots로 첨부 사진에서 잘라 보여 주고, 장면은 "Extreme close-up of the <부분> of the same <상품>"으로 시작하고, 부분마다 생김새와 그래서 좋은 점을 설명합니다. (나) wear가 비어 있지 않으면 착용·사용 모습(worn): 사람이 실제로 메고 입고 들고 안고 달아 둔 사진 3~4장. (다) 판매자가 적은 특징마다 이미지가 있는 구역 하나씩: 무엇인지, 그래서 어떤 점이 편한지, 언제 어떻게 쓰는지. 구성품, 색, 무게, 배송, 교환은 따로 구역을 만들지 않고 짧은 목록에 모읍니다. (라) 크기(size): 판매자가 크기나 무게를 적었을 때만. 상품 정보 표, 질문과 답, 배송·교환 안내는 페이지 끝에 저절로 붙으니 만들지 않습니다.
          - 판매자가 적은 특징이 적어도 짧게 끝내지 않습니다. 사진에 확실히 보이는 생김새(표정, 색 조합, 모양, 무늬, 눈에 띄는 부분)를 하나씩 장점으로 풀고, 쓰는 모습과 어울리는 옷차림, 장소, 순간을 사진과 함께 보여 줍니다. 특징이 3개보다 적으면 사진에 보이는 생김새와 쓰는 방법에서 서로 다른 장점을 골라 이미지 구역을 3개 이상 만듭니다. 같은 부분(예: 얼굴, 바지)을 세 구역 넘게 말하지 말고 구역마다 다른 부분이나 다른 순간을 다룹니다. 다만 안 보이는 소재, 기능, 수납, 크기는 지어내지 않습니다.
          - label: 제목 위 작은 말, 10자 이내. 필요 없으면 빈 문자열(point에는 번호가 저절로 붙습니다). title: 6~24자. body: point는 3~4문장, 다른 이미지 구역은 2~3문장. 첫 문장은 45자 이내로 핵심만 씁니다(진하게 따로 보이므로 이 문장만 읽어도 뜻이 통해야 합니다). 다음 문장은 구체적인 상황과 쓰는 방법. 한 문장에 한 가지만, 40자 안팎으로 짧게 끊습니다. 꼭 기억할 말은 *별표*로 한 번 감싸도 됩니다(형광펜처럼 보입니다). 나머지 구역은 1문장이나 빈 문자열.
          - 구체적으로 쓰기: 판매자가 적은 숫자와 조건(크기, 무게, 시간, 횟수, 범위, "~까지", "~이상")은 그 특징의 point 본문이나 items에 빠짐없이 그대로 넣습니다. 숫자를 먼저 말하고 그래서 무엇이 되는지 잇습니다. 예(우산): "230g이에요. 노트북 옆에 넣어도 어깨가 처지지 않아요." 적힌 숫자가 없으면 지어내지 말고 위치, 모양, 손동작처럼 눈에 보이는 것으로 구체적으로 씁니다. "더 편리하게", "감성을 더해요", "공간에 여유를"처럼 다른 상품에 그대로 붙여도 되는 말은 제목에도 본문에도 쓰지 않습니다.
          - layout: 아래에서 고르고, 이웃한 구역은 서로 다르게(point끼리는 이어져도 됩니다), 전체에서 6가지 이상 씁니다. 고른 양식이 쓰지 않는 구성은 쓰지 않습니다. 사실을 크게 보여 주는 spotlight, meter, tiles, around, reasons 중 내용에 맞는 것을 2가지 이상 앞쪽에 씁니다. 글 구성이 두 번 이어지지 않게 사이에 이미지 구성을 둡니다. 이번에는 \(featured.joined(separator: ", ")) 중 1가지 이상을 꼭 넣습니다.
            이미지 구성: poster(큰 사진 위로 이어진 제목), caption(큰 사진 아래로 이어진 제목), split(좌우로 나눔), overlap(사진 위에 겹친 카드), frame(제목과 액자 사진), circle(동그란 사진), slant(비스듬히 자른 사진), scenes(쓰는 장면 사진 2~4장, items가 사진 설명), point(번호와 제목, 큰 사진, 자세한 설명과 확인 목록), gallery(나란히 놓은 가까운 사진 2개나 4개, items가 사진 설명), worn(사람이 착용하거나 사용하는 큰 사진 3~5장, items가 사진 설명), detail(전체 모습과 부분 사진 3~6장, items가 "이름: 설명" 형식이고 설명은 25~55자), process(등록 사진으로 변화나 조리 과정을 순서대로 크게 보여 줌. 사진 2장 이상, items가 단계 설명. 이어지는 사진이 있을 때만), size(흰 바탕의 전체 모습 1장, items가 "높이: 30cm"처럼 판매자가 적은 치수와 무게. 치수마다 항목 하나로 나누고 이름은 가로, 세로, 높이, 깊이, 지름, 바닥 폭 중에서 판매자가 적은 뜻 그대로 고릅니다. 사진에 화살표로 그려집니다), tiles(큰 사진 1장과 사실 타일 3~5개. items는 "글루타치온: 100mg"처럼 "이름: 짧은 사실")
            글 구성: spotlight(가장 센 사실 하나를 화면 폭만큼 크게. items 첫째는 "초저분자 콜라겐: 1,800mg"처럼 "이름: 숫자와 단위"나 "이름: 짧은 말(8자 이내)", 이어서 덧붙일 사실 0~3개도 "이름: 내용"), meter(비율을 막대 길이로 견줌. items는 "비타민 C: 100%"처럼 "이름: 숫자%" 3~8개. 같은 기준의 비율만 모으고 무엇의 비율인지 본문에 밝힙니다), reasons(큰 번호가 붙은 살 이유 3~5개. items는 "이유 한마디: 1~2문장 설명"), \(!cuts.isEmpty ? "around(배경을 지운 상품을 가운데 두고 둘레에 사실 4개나 6개. items는 \"이름: 15자 이내 설명\"), " : "")statement(큰 한마디), cards(특징 카드), steps(번호 순서), bubbles(구매자의 속마음 말풍선), stickers(짧은 낱말 3~6개를 알약 모양으로 모음), checks(추천 대상 확인 목록), compare(왼쪽 불편, 오른쪽 달라지는 점. items는 "불편 > 달라지는 점" 형식이고 양쪽 각각 14자 이내. 왼쪽은 구매자가 흔히 겪는 불편이고 오른쪽은 판매자가 적었거나 사진에 보이는 사실만. 다른 회사 상품을 깎아내리지 않습니다), number(큰 숫자 2~3개. items는 "노트북 수납: 15인치"처럼 "이름: 숫자와 단위" 형식이고 판매자가 적은 숫자만. 크기는 size에 쓰고, 자랑할 숫자가 없으면 쓰지 않습니다), table(표. items는 "이름: 내용" 형식)
          - items: 글 구성(statement 제외)은 2~4개(table, meter, around, spotlight, reasons는 위에 적은 대로), size는 적힌 치수와 무게 수만큼, point는 확인할 점 2~3개, scenes, gallery, worn, detail, process는 사진 수만큼. 각 20자 이내(detail은 형식대로 더 길게)이고 반드시 한국어로 씁니다(영어 장면 설명을 옮겨 적지 않습니다). 나머지는 빈 배열.
          - scenes: 이미지 구성은 새로 만들 이미지 장면 1개(scenes와 gallery는 2~4개, worn은 3~5개, detail은 3~6개), 글 구성은 빈 배열. 이미지 수에는 제한이 없으니 설명에 필요한 만큼 넣습니다. 사진으로 보여 줄 수 있는 내용은 이미지 구성으로 만듭니다. gallery와 detail은 첨부 사진에 보이는 부분만 가까이 보여 줍니다. 안쪽, 뒷면, 바닥처럼 첨부 사진에 안 보이는 부분은 어떤 이미지로도 그리지 말고 글로 설명합니다.
          - photos: scenes와 개수와 순서가 같은 배열. 새로 그릴 자리는 0, 등록 사진을 그대로 보여 줄 자리는 그 사진 번호이고, 이때 scenes의 그 자리에는 "\(PhotoUse.registered)"라고만 씁니다. \(PhotoUse.rule(photoCount))
          - spots: detail 구역에서만 scenes와 개수와 순서가 같은 배열, 다른 구역은 빈 배열. 전체 모습 자리는 photo 0. 부분 자리는 그 부분이 가장 또렷한 첨부 사진 번호와, 그 부분만 꼭 맞게 둘러싼 네모(x, y는 왼쪽 위, width, height. 사진 전체를 0~1로 본 비율)를 적습니다. 서로 다른 부분을 고르고, 네모가 겹치지 않게 합니다. 그 네모에 실제로 보이는 것만 items에 설명합니다.
          - 이어지는 과정(변화, 변신, 조리, 쓰는 순서)의 사진은 process 구역 하나에 모아 순서대로 놓습니다. items에는 그 단계에서 무슨 일이 일어나는지 씁니다. 넣기, 끓이기, 담기 같은 중간 단계의 사진이 첨부되지 않았으면 그 순서는 steps 구역에 글로만 적습니다. 새로 그리는 이미지는 언제나 완성된 모습이라, scenes나 process에 조리 단계를 사진 설명으로 적으면 어긋납니다. 과정이 아닌 사진은 그 사진이 보여 주는 내용을 말하는 구역(detail, worn, point, frame 등)에 넣습니다.
        - 이미지 장면(heroScene, scenes) 쓰는 법: 바로 그 구역의 제목과 본문이 말하는 내용을 눈으로 보여 주는 장면이어야 합니다. 글을 읽지 않아도 뜻이 통해야 합니다.
          - point의 장면은 그 장점이 일어나는 바로 그 순간을 보여 줍니다. 상품이 가만히 놓인 예쁜 사진은 point에 쓰지 않습니다. 장점마다 무엇을 하고 있어야 보이는지 먼저 떠올리세요. 예: 넉넉한 수납은 넣을 물건을 상품 옆에 가지런히 놓고 나서기 직전의 순간, 가벼움은 손가락 두 개로 드는 순간, 낮은 높이는 문 아래를 지나는 순간, 물 빠짐은 구멍으로 물이 떨어지는 순간. 특징이 생김새면 그 부분을 화면 가득 보여 줍니다.
            안쪽이나 펼친 모습처럼 첨부 사진에 안 보이는 것이 필요하면 밖에서 보이는 동작이나 크기를 짐작하게 하는 익숙한 물건을 옆에 놓아 보여 줍니다. 시험 장면, 측정기, 인증서, 전후 비교처럼 증거로 보이는 장면은 만들지 않습니다. 판매자가 적은 정도보다 과장하지 않습니다.
          - 장소, 빛, 구도, 거리, 소품, 움직임(바람, 햇살, 물방울, 흔들림 등 상품에 자연스러운 것. 김은 뜨거운 음식과 음료에만)을 50단어 이내로 구체적으로 영어로 씁니다(이미지 모델이 영어를 가장 잘 따릅니다). "The same <상품>"으로 시작합니다. 장면에는 상품의 색을 적지 않습니다. 첨부 사진에 없는 색, 종류, 구성품은 판매자가 적었어도 그리지 말고 글로만 알립니다. 저녁이나 밤 장면도 방 전체와 상품이 환히 보이게 "evening, room lit brightly by soft neutral white lamps"처럼 쓰고, dark, night, dim은 쓰지 않습니다. 장면마다 장소와 거리와 각도를 다르게 합니다.
          - 첨부 사진은 상품의 생김새를 알려 주는 참고 자료입니다. 첨부 사진의 배경이나 구도를 따라 하지 않습니다.
          - 상품은 첨부 사진에 보이는 면이 보이게 하고, 안 보이는 뒷면, 옆면, 안쪽, 펼치거나 연 모습은 쓰지 않습니다. 상품이 화면에 크게 나오게 합니다. 포장 상자에 그려진 인물이나 물건을 상자 밖의 실물로 그리지 않습니다.
          - 사진에 여러 종류가 함께 있으면 장면마다 하나만 골라 "The same <그 종류만의 색, 옷차림, 무늬> <상품>"으로 부르고, 함께 쓰는 문구도 그 종류에 맞춥니다. 여러 개를 섞으면 이미지 모델이 세상에 없는 상품을 그립니다. 번호표, 가격표, 스티커는 넣지 않습니다.
          - wear가 비어 있지 않으면 worn 구역 전부와, 착용해야 뜻이 통하는 point 한두 개만 사람이 쓰는 모습으로 만듭니다. 나머지는 상품과 소품으로 보여 줍니다. wear에 적은 방법 그대로, "The same <상품> worn/held/hugged ... by an adult"로 쓰고 옷차림(무늬 없는 단정한 옷), 자세, 장소, 각도(뒤, 옆, 앞)를 장면마다 다르게 합니다. 상품 정면이 카메라를 향해 크게 보이게 합니다. 사람은 언제나 어른이고, 첨부 사진에 보이는 상품의 면이 카메라 쪽을 향해야 합니다. 얼굴이 나오지 않게 "framed from the neck down", "seen from behind"처럼 적습니다. 손은 쥐기, 안기, 끈 잡기 같은 단순한 동작만.
          - 음식은 worn 구역을 사람이 맛있게 먹는 모습 2~3장으로 만듭니다. 하나는 "a smiling adult happily eating it, about to take a bite with chopsticks(또는 fork, spoon, hand), front view, the food large in front"처럼 얼굴까지, 하나는 "chopsticks lifting one bite above the dish, extreme close-up"처럼 한 입을 크게 씁니다. 이때만 얼굴이 나와도 됩니다.
          - 같은 크기, 같은 각도로 상품만 놓인 사진이 되풀이되면 지루합니다. 전체 장면을 놓고 화면 가득 가까이, 조금 떨어져 공간과 함께, 손이나 사람과 함께, 소품과 나란히가 고루 섞이게 하고, 이웃한 구역은 거리와 배경 밝기를 다르게 합니다.
          - 상품은 실제 크기로 보이게 합니다. 판매자가 적은 크기에 맞추고, 큰 상품을 열쇠고리처럼 작게 그리거나 그 반대로 그리지 않습니다. 키링이 아닌 상품을 가방에 매달지 않습니다. 손바닥보다 작은 상품은 모든 장면에서 "The same small <상품>"이라고 쓰고, worn 구역은 손바닥에 올린 모습, 손끝으로 고리를 든 모습, 큰 천 가방 끈에 단 모습 한 장씩으로 만듭니다(가방을 멘 사람 전체를 찍으면 상품이 작아져 얼굴이 뭉개집니다). 화장품처럼 한 손에 쥐는 상품이 손과 함께 나오면 "The same small <상품>, as long as the adult hand, ..."으로 시작합니다.
          - 침대, 책상, 조명처럼 지니지 않는 상품은 worn 구역을 만들지 않고 사람 없이 펼친 책, 안경 같은 소품으로 쓰는 순간을 보여 줍니다. 얼굴, 유명 장소, 다른 브랜드, 글자는 넣지 않습니다. 적지 않은 기능이나 구성품이 있는 것처럼 보이면 안 됩니다.
        - productEnglish: 이미지 모델에 보낼 상품 설명. 상품의 종류, 색, 재질, 모양, 부품을 사진에 보이는 대로 영어 40단어 이내로 씁니다. 상품이 한 가지 색이면 색 이름을 적지 말고 "in exactly the same color as the reference image"라고 씁니다(색 이름을 적으면 이미지 모델이 사진과 다른 색으로 그립니다). 부품마다 색이 다르면 부품별로 짙고 옅은 정도까지 적습니다(예: "very dark walnut brown", 그냥 "wood-tone"은 안 됨). 배경, 소품, 종이, 가격표, 번호표는 빼세요.
        - 판매 페이지입니다. 적히지 않은 치수, 구성, 조작 방법을 "정보에 없어요", "포함 여부를 확인하세요"처럼 말하는 구역, 본문, 항목을 만들지 않습니다. 그런 내용은 checkItems에만 적습니다.
        - faqs: 판매자가 적은 정보로 확실히 답할 수 있는 것만 모두 씁니다. "안내되어 있지 않다", "확인해 달라"는 답은 쓰지 말고 checkItems에 적습니다. 가격과 상품명은 질문으로 넣지 않습니다. 쓸 만한 질문이 없으면 빈 배열로 둡니다.
        - specs: 판매자가 적은 정보와 사진에서 확실히 보이는 색상만. 가격과 배송 정보는 넣지 않습니다. 없으면 빈 배열.
        """
    }

    static let schema = Schema.object([
        ("productName", Schema.string),
        ("plan", Schema.array(Schema.object(["fact", "worry", "change", "moment"].map { ($0, Schema.string) }))),
        ("wear", Schema.string),
        ("design", Schema.object([("concept", Schema.string), ("background", Schema.string), ("surface", Schema.string), ("accent", Schema.string), ("pop", Schema.string),
                                  ("type", Schema.oneOf(["impact", "elegant", "friendly", "modern", "cute"])), ("shape", Schema.oneOf(["sharp", "soft", "round"])),
                                  ("format", Schema.string), ("cut", Schema.integer), ("hero", Schema.oneOf(DetailPage.heroLayouts + ["stage"])), ("story", Schema.oneOf(DetailPlan.stories.map(\.id)))])),
        ("headline", Schema.string), ("subheadline", Schema.string), ("highlights", Schema.strings), ("heroScene", Schema.string), ("productEnglish", Schema.string),
        ("sections", Schema.array(Schema.object([("layout", Schema.oneOf(DetailPage.layouts)), ("label", Schema.string), ("title", Schema.string), ("body", Schema.string),
                                                 ("items", Schema.strings), ("scenes", Schema.strings), ("photos", Schema.array(Schema.integer)),
                                                 ("spots", Schema.array(Schema.object([("photo", Schema.integer), ("x", Schema.number), ("y", Schema.number), ("width", Schema.number), ("height", Schema.number)])))]))),
        ("faqs", Schema.array(Schema.object([("question", Schema.string), ("answer", Schema.string)]))),
        ("specs", Schema.array(Schema.object([("label", Schema.string), ("value", Schema.string)]))),
        ("checkItems", Schema.strings),
    ])
}
