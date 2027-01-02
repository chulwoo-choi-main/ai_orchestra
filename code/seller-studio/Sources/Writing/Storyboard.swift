import CoreGraphics
import Foundation

/// 문구를 쓰기 전에 잡는 숏폼 구성안. 비교 자료에서 배운 점을 이 상품의 장면 순서로 옮긴다.
struct Storyboard: Codable, Sendable {
    struct Scene: Codable, Sendable { var role: String; var show: String; var say: String; var action: String; var photos: [Int]? }
    var buyer: String
    var idea: String
    var learned: [String]
    var scenes: [Scene]

    /// 문구를 쓸 AI에게 넘기는 장면표.
    var table: String { scenes.enumerated().map { "\($0.offset + 1). \($0.element.role) | 보여 줄 것: \($0.element.show) | 전할 말: \($0.element.say) | action \($0.element.action) | 등록 사진 \(($0.element.photos ?? []).description)" }.joined(separator: "\n") }

    /// 판매자에게 보여 주는 구성.
    var notes: [String] {
        ["살 사람: \(buyer)", "이야기: \(idea)"] + learned.map { "비교에서 배운 점: \($0)" } + scenes.enumerated().map { "장면 \($0.offset + 1) \($0.element.role): \($0.element.show)\(($0.element.photos ?? []).isEmpty ? "" : " (등록한 사진 \($0.element.photos!.map { "\($0)" }.joined(separator: " → "))번)")" }
    }

    /// 꼭 넣어야 하는 쓰는 모습의 수.
    static func least(_ scenes: Int) -> Int { scenes >= 6 ? 2 : 1 }

    /// 쓰는 모습과 먹는 모습을 나누는 기준. 구성안, 참고영상, 문구가 함께 쓴다.
    static let actionRule = """
    action은 상품을 실제로 쓰는 모습인지입니다. eat: 판매 상품이 먹거나 마시는 것일 때, 사람이 맛있게 먹거나 마시는 모습. use: 그 밖의 물건을 사람이 원래 쓰임대로 쓰는 모습(가방은 어깨에 멤, 컵은 손에 듦, 옷은 입음, 인형은 품에 안음, 조명은 켜 놓고 그 앞에서 책을 읽음). none: 상품만 있거나 글자만 있는 장면. 그릇이나 컵처럼 음식을 담는 물건은 음식이 아니므로 use입니다.
    """
}

extension CopyWriter {
    /// 비슷한 상품과 영상을 비교한 자료로 장면 순서를 먼저 정한다. 정하지 못하면 nil이고, 그때는 문구를 쓰면서 함께 정한다.
    static func storyboard(photos: [CGImage], info: ProductInfo, market: MarketReport?) async throws -> Storyboard? {
        let prompt = """
        당신은 상품을 파는 세로 숏폼을 기획하는 감독입니다. 문구를 쓰기 전에 장면 구성을 먼저 잡습니다. 첨부 이미지는 판매할 상품입니다. 명령 실행, 파일 읽기, 웹 검색은 하지 말고 바로 답하세요.

        \(facts(info))
        \(marketText(market))

        차례대로 생각하세요: 누가 왜 사는가 → 무엇이 망설이게 하는가 → 비슷한 상품과 영상은 무엇을 먼저 보여 주고 무엇을 빠뜨리는가 → 그러면 이 상품은 어떤 순서로 보여 줘야 끝까지 보고 사고 싶어지는가.

        - buyer: 이 상품을 살 사람과 상황을 구체적인 한 문장으로.
        - idea: 처음부터 끝까지 이어지는 이야기 한 문장. 특징을 늘어놓지 말고 불편이나 바람에서 시작해 달라진 모습으로 끝냅니다.
        - learned: 비교 자료에서 배워 이 구성에 실제로 쓴 점 최대 3개. 해요체로 40자 이내. 비교 자료가 없으면 빈 배열. 자료에 없는 내용을 배운 것처럼 쓰지 않습니다.
        - scenes: 8~12개. 판매자가 적은 정보가 아주 적으면 6개까지 줄여도 됩니다.
          - 이 뼈대를 상품에 맞게 바꿔 씁니다: 1) 첫 2초에 멈추게 하는 장면. 상품이 가장 매력적인 순간이나 구매자가 바로 자기 이야기로 느낄 상황 2) 무엇인지 알게 하는 상품 등장 3) 가장 센 장점과 그것을 보여 주는 쓰는 모습 4) 다음 장점과 다른 장소에서 쓰는 모습 5) 가까이 본 생김새 6) 망설임을 풀어 주는 사실 7) 배송 같은 혜택 8) 지금 살 이유와 마무리.
          - role: 이 장면이 맡은 일 20자 이내. show: 화면에 보일 것(장소, 상품, 행동) 50자 이내. say: 전할 사실이나 마음 하나 30자 이내.
          - \(Storyboard.actionRule)
          - eat이나 use인 장면을 두세 개 넣고, 서로 다른 장소나 순간으로 나눕니다. 하나는 앞쪽 절반에 넣습니다.
          - 음식은 음식이 가장 맛있어 보이는 순간(윤기, 김, 한 입 들어 올리기)과 맛있게 먹는 모습을 넣습니다. 사진에 포장만 보이면 내용물의 모양을 지어내지 말고, 포장을 들거나 식탁에서 막 먹으려는 모습으로 합니다.
          - photos: 이 장면에 보여 줄 등록 사진 번호. 새로 그릴 장면과 글자 장면은 빈 배열. \(PhotoUse.rule(photos.count))
          - 이어지는 과정의 사진은 한 장면에 [2, 3]처럼 \(ShortsCopy.photosPerScene)장까지 함께 적습니다. 그 장면 안에서 동영상처럼 이어집니다. 과정이 길면 이웃한 장면으로 나눕니다. 서로 관계없는 사진은 장면을 나눕니다.
        - 판매자가 적지 않은 효능, 맛, 소재, 구성, 후기는 넣지 않습니다. 상품 가격도 넣지 않습니다. 남의 상표나 영상 속 문장을 옮기지 않습니다.\(HealthFood(info)?.rules ?? "")
        """
        let schema = Schema.object([("buyer", Schema.string), ("idea", Schema.string), ("learned", Schema.strings),
            ("scenes", Schema.array(Schema.object([("role", Schema.string), ("show", Schema.string), ("say", Schema.string), ("action", Schema.oneOf(["none", "use", "eat"])), ("photos", Schema.array(Schema.integer))])))])
        do {
            var board: Storyboard = try await ask(prompt, schema: schema, photos: photos, effort: "medium")
            if market == nil { board.learned = [] }
            CommandLog.note("[구성안]\n" + board.notes.joined(separator: "\n"))
            return board.scenes.count >= 4 ? board : nil
        } catch is CancellationError { throw CancellationError() } catch { return nil }
    }
}
