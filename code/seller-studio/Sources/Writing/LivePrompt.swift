import Foundation

/// "사람이 쓰는 영상"을 고르면 숏폼 지시문 끝에 붙이는 말. 앞의 규칙보다 먼저 따르게 한다.
enum LivePrompt {
    static func text(photoCount: Int, fast: Bool, follows: Bool) -> String {
        let order = follows ? "장면 수와 순서는 참고영상을 따르되, 새로 그리는 이미지 장면은 모두 아래처럼 사람이 쓰는 장면으로 합니다." : """
        장면은 \(fast ? "6" : "8")개 안팎으로 합니다. 글자 장면(type, band)은 넣지 않습니다. 등록 사진은 마지막 장면 하나에(5장이 넘으면 마지막 두 장면에) 모아 실제 상품을 보여 주고, 나머지는 모두 사람이 쓰는 장면입니다.
        """
        return """


        [사람이 쓰는 영상] 이 규칙은 위의 모든 규칙보다 먼저입니다. 위에서 사람, 얼굴, 손의 움직임을 쓰지 말라고 한 말은 여기서는 따르지 않습니다.
        사진을 넘겨 보여 주는 광고가 아니라, 평범한 한 사람이 상품을 실제로 쓰는 모습을 옆에서 찍은 영상입니다.
        - \(order)
        - person: 영상 내내 나오는 한 사람. sex는 female이나 male, age는 이 상품을 살 만한 어른의 나이(20~80), look은 머리 모양과 옷을 영어 20단어 이내로("with straight shoulder-length hair, wearing a plain cream knit sweater and beige trousers"). 옷은 무늬 없는 단색이고 상품과 다른 색입니다. 모든 장면에서 이 옷차림입니다.
        - 사람이 쓰는 장면은 하루가 흘러가듯 이어집니다. 장면마다 장소, 각도, 동작이 다릅니다. 컵처럼 손에 드는 상품은 가슴 높이로 들어 얼굴과 함께 보이게 합니다. 머리부터 엉덩이까지 보이는 거리이고, 머리나 상품이 화면 밖으로 잘리는 가까운 거리는 쓰지 않습니다. 첫 장면부터 상품을 쓰고 있습니다.
        - visual: 영어 30단어 이내. "The same <상품>"으로 시작해 상품이 있는 자리, 장소, 빛만 씁니다("The same mug held in one hand in a bright kitchen, soft morning daylight"). 사람의 생김새와 옷은 쓰지 않습니다. 장소는 좁고 조용한 곳으로 하고 배경은 단순하게 합니다.
        - start: 동작을 막 시작하는 모습. end: 3초 뒤 동작을 마친 모습. motions: 그 사이의 움직임 하나. 모두 영어 25단어 이내로, 사람 이름이나 she 없이 동작부터 씁니다.
          예) start "sitting on a sofa holding the mug at chest height, one hand on the handle and the other hand around the cup, looking at it", end "drinking from the mug held in both hands, the rim touching the lips, eyes looking softly down at the mug", motions ["slowly raises the mug with both hands to the lips and takes a sip"]
          예) start "walking slowly on a quiet park path with the bag on one shoulder, both arms hanging relaxed down along the body", end "still walking at the same distance from the camera, the other foot in front, the bag still on the same shoulder", motions ["walks forward with calm natural steps"]
        - 두 손이 어디에 있는지 start와 end에 모두 적습니다. 두 손으로 함께 들거나, 한쪽 어깨에 메는 상품은 두 팔을 자연스럽게 내리거나, 메지 않고 두 손으로 끈을 잡아 몸 앞에 듭니다. 메는 상품을 든 손에 컵 같은 다른 물건을 들지 않습니다. 할 일이 없는 손을 적지 않으면 손이 잘리거나 셋으로 그려집니다.
        - 표정은 편하게 다문 입에 옅은 미소입니다. 활짝 웃기, 윙크, 놀란 표정은 쓰지 않습니다.
        - start와 end는 같은 자리, 같은 카메라입니다. 손이나 고개 하나만 크게 움직입니다. 처음부터 끝까지 상품이 잘 보입니다.
          잘 되는 동작: 들어 올려 마시기, 숟가락이나 젓가락으로 한 입 가져가기, 품에 안기, 얼굴 가까이 들어 보기, 멘 채로 같은 거리에서 천천히 걷기(카메라 쪽으로 다가오면 상품이 화면 밖으로 밀려납니다), 멘 채로 가만히 서서 숨 쉬기, 앉은 채 몸을 기대기, 상품을 내려다보기.
          얼굴이 향한 쪽은 start와 end가 거의 같습니다. 고개를 옆으로 돌리거나 몸을 돌리면 얼굴이 다른 사람으로 바뀝니다.
          쓰지 않을 동작: 고개나 몸을 크게 돌리기, 뚜껑이나 봉지를 열기, 붓기, 짜기, 바르기, 끈 묶기, 단추와 지퍼, 잔이나 상품을 내려놓기, 두 손이 서로 다른 일을 하기, 손가락으로 작은 것 집기, 뛰기, 말하기, 카메라를 보고 권하기. 이런 쓰임은 그 바로 전이나 바로 뒤의 모습으로 보여 줍니다.
        - 상품 겉에 글자가 인쇄돼 있으면(상자, 병, 봉지, 튜브) 상품은 앞에 그대로 놓여 있고, 사람은 그 뒤에서 상품을 만지지 않고 움직입니다. 손에 드는 것은 투명한 물잔, 무늬 없는 머그잔, 숟가락 가운데 하나입니다. 알약과 가루는 손에 들지 않습니다.
        - action은 use나 eat, photos는 빈 배열, layout은 sticker로 합니다. 등록 사진 장면은 start와 end를 빈 문자열로 두고 layout을 card로 합니다.
        - 문구와 음성은 화면의 동작과 맞아야 합니다. 나오는 사람은 지어낸 인물이므로 "써 보니 좋았어요", "제가 매일 써요"처럼 산 사람의 후기로 들리는 말은 쓰지 않습니다.
        """
    }

    /// 장면마다 더 받을 것.
    static let acts = [("start", Schema.string), ("end", Schema.string)]
    /// 영상 전체에 한 번 받을 것.
    static let cast = [("person", Schema.object([("sex", Schema.oneOf(["female", "male"])), ("age", Schema.integer), ("look", Schema.string)]))]
}
