import Foundation

/// 건강기능식품과 영양 성분을 내세우는 식품에서 지킬 광고 규정.
/// 근거: 식품 등의 표시·광고에 관한 법률 제8조와 제10조, 같은 법 시행령 별표 1.
struct HealthFood: Sendable {
    /// functional: 판매자가 건강기능식품이라고 적음. general: 일반식품이라고 적음. unknown: 영양제로 보이지만 적지 않음.
    enum Kind: Sendable { case functional, general, unknown }

    static let disclaimer = "질병의 예방 및 치료를 위한 의약품이 아닙니다."

    let kind: Kind
    /// 판매자가 적은 기능성 내용. 인정받은 문구를 줄이거나 바꾸면 안 되므로 글자 그대로만 쓴다.
    let functions: [String]
    /// 먹는 방법과, 먹을 때 주의할 점.
    let directions: [String], cautions: [String]
    private let name: String, lines: [String]

    /// `given`은 판매자가 상품명을 적지 않았을 때 AI가 사진을 보고 지은 이름이다.
    init?(_ info: ProductInfo, name given: String = "") {
        let called = info.name.trimmed.isEmpty ? given : info.name
        let text = ([called] + info.featureLines).joined(separator: "\n")
        let isGeneral = text.contains(#/일반 ?식품|기타 ?가공품|캔디류|당류 ?가공품|음료류|혼합 ?음료|건강 ?기능 ?식품(이|은)? ?아/#)
        let isFunctional = !isGeneral && text.contains(#/건강 ?기능 ?식품/#)
        guard !Self.isTool(called), isFunctional || Self.isSupplement(text) || Self.isNamedFood(called, text: text) else { return nil }
        kind = isFunctional ? .functional : isGeneral ? .general : .unknown
        name = called.trimmed
        lines = info.featureLines
        let functions = isGeneral ? [] : info.featureLines.filter { $0.contains(Self.approved) && !$0.contains(Self.always) }
        let cautions = info.featureLines.filter { !functions.contains($0) && !$0.contains(Self.praise) && ($0.contains(#/주의|이상 ?사례|알레르기|알러지|특이 ?체질|임산부|수유부/#) || $0.contains(Self.advice)) }
        directions = info.featureLines.filter { !functions.contains($0) && !cautions.contains($0) && !$0.contains(Self.always) && $0.contains(#/섭취|하루 ?(?:[0-9]|한|두|세|네)|[1-9]일 ?[1-9]회|물과 함께|드세요/#) }
        (self.functions, self.cautions) = (functions, cautions)
    }

    /// 약통이나 절편기처럼 영양제를 담거나 다루는 물건인지.
    private static func isTool(_ name: String) -> Bool {
        name.contains(#/(?:보관함|보관통|정리함|약통|케이스|디스펜서|절편기|착즙기|제조기|커터|절단기|분쇄기|쉐이커|텀블러|인형|피규어|티셔츠|키링|스티커|캔들|방향제)(?:\s*\S{0,6})?$/#)
    }

    /// 상품명에 영양 성분이 있고, 바르거나 쓰는 물건이라는 말이 없는지. 특징을 적지 않으면 먹는 것인지 알 수 없으므로, 규정을 놓치지 않게 먹는 것으로 본다.
    private static func isNamedFood(_ name: String, text: String) -> Bool {
        name.contains(#/비타민|콜라겐|마그네슘|히알루론산|칼슘|아연|글루타치온|(?i:vitamin|collagen|magnesium|glutathione)/#)
            && !text.contains(#/강아지|고양이|반려|애견|화장품|크림|세럼|앰플|에센스|로션|마스크|샴푸|비누|바르|토너|스킨|미스트|패드|패치|팩(?:$|\s)|밤(?:$|\s)|멀티밤|립밤|클렌|트리트먼트|헤어|바디|치약|가글|쿠션|파운데이션|선스틱|필터|샤워|램프|냄비|프라이팬|도금|합금|전지|배터리|비료|이불|양말|(?i:cream|serum|ampoule|essence|lotion|mask|shampoo|soap|toner|mist|patch)/#)
    }

    /// 먹는 상품인지. 상품명에 성분만 있고 먹는 것이라고 적지 않았어도 먹는 것으로 본다. 섭취 횟수를 살필 때 쓴다.
    static func isTaken(name: String, text: String) -> Bool {
        !isTool(name.trimmed) && (isSupplement(text) || text.contains(#/섭취|캡슐|먹는|마시는|드세요|구미|젤리|스쿱|비타민|콜라겐|마그네슘|히알루론산|칼슘|아연|글루타치온|유산균|[0-9] ?(?:정|포|스틱)(?![가-힣])/#))
    }

    /// 영양 성분을 내세우는 먹는 상품인지. 같은 성분의 화장품과 동물용 상품은 다른 규정을 따르므로 뺀다.
    private static func isSupplement(_ text: String) -> Bool {
        let eaten = text.contains(#/섭취|캡슐|먹는|마시는|드세요|구미|젤리|스쿱|[0-9] ?(정|포|스틱)/#)
        if text.contains(#/강아지|고양이|반려|애견/#) || (!eaten && text.contains(#/화장품|크림|세럼|앰플|에센스|로션|마스크|샴푸|비누|바르/#)) { return false }
        return text.contains(#/영양제|유산균|프로바이오틱스|오메가 ?-?3|홍삼|루테인|엠에스엠|(?i:\bMSM\b)|밀크 ?씨슬|글루코사민|크릴 ?오일|프로폴리스|보스웰리아|코엔자임|쏘팔메토|가르시니아|1일 ?섭취|섭취량|보충제|프로틴|단백질 ?(?:쉐이크|파우더|보충)|크레아틴|아르기닌|비오틴|멜라토닌|엽산|테아닌|차전자피|스피루리나|클로렐라|새싹 ?보리|노니|침향|공진|경옥고|흑염소|녹용|흑마늘|진액|센트룸|효소 ?(?:식품|분말|스틱)|다이어트 ?(?:차|식품|보조)|(?:배|양파|양배추|사과|석류|호박|칡|도라지|포도|비트|당근|여주|(?i:ABC)) ?즙/#)
            || (eaten && text.contains(#/비타민|콜라겐|마그네슘|히알루론산|칼슘|아연|석류/#))
    }

    // MARK: 쓰면 안 되는 말

    /// 식약처가 인정하는 기능성 문구의 끝말.
    private static var approved: Regex<Substring> { #/도움을? ?(?:줄 ?수 ?있|줌|줍니다|줘요)|(?:에|는데|는 데) ?필요/# }
    /// 어떤 식품 광고에도 쓰면 안 되는 말.
    private static var always: Regex<Substring> {
        #/치료|치유|완치|처방|항암|암 ?예방|특효|즉효|직빵|명약|만병|\b약 ?대신|\b약보다|의약품|부작용(?:이|은|도)? ?(?:없|걱정)|체험기|체험담|복용|알약|다른 약|먹고 ?나서|효과|효능|먹어 ?본 ?(?:사람|분)|(?:의사|약사|한의사|전문의|교수|전문가)(?:가|도|들이|들도|의)? ?(?:추천|권하|권장|선택|인정|보증)|주문 ?쇄도|특수 ?제법|한방(?:차|약|원료| )|통증|염증|독소|해독|디톡스/#
    }
    /// 인정 문구 안에만 나올 수 있는 병과 증상의 이름.
    private static var illness: Regex<Substring> { #/관절염|고혈압|저혈압|당뇨|고지혈|치매|비염|아토피|위염|장염|변비|설사|불면|우울증|골다공증|지방간|탈모|천식|독감|백내장|녹내장|황반 ?변성|비문증|안구 ?건조증|심근 ?경색|뇌졸중|중풍|동맥 ?경화|부정맥|빈혈|통풍|구내염|잇몸병|감기|폐렴|간염|간경화|위궤양|역류성|대장염|과민성|갑상선|전립선염|요실금|두통|몸살|어지럼|이명|알츠하이머|파킨슨|디스크|오십견|예방|질병|질환/# }
    /// 일반식품을 건강기능식품으로 잘못 알게 하는 말.
    private static var posing: Regex<Substring> { #/영양제|기능성|건강 ?기능 ?식품(?! ?(?:이|은)? ?아)/# }
    /// 인정 문구 밖에서 쓰면 기능성을 말하는 것으로 읽히는 몸의 부위와 상태.
    private static var body: Regex<Substring> {
        #/관절|연골|무릎|기관지|호흡기|목 ?건강|혈관|심장|두뇌|시력|전립선|방광|신장|위 ?건강|치아 ?건강|모발|손톱|허리|뼈|혈행|혈압|혈당|혈액|콜레스테롤|중성 ?지질|면역|장 ?건강|배변|쾌변|화장실|유해균|눈 ?건강|건조한 눈|침침|피로|활력|기력|원기 ?회복|체지방|다이어트|살이 ?빠|노화|항산화|주름|탄력|피부|갱년기|숙면|기억력|간 ?건강|소화|속이 ?편|몸이 ?(?:가벼|달라|좋아)|건강해|건강을 ?(?:되찾|지키|챙)|가뿐|개운/#
    }

    /// 상담을 받거나 그만 먹으라고 알리는 주의 문장. "당뇨에 좋아요, 의사와 상담하세요"처럼 효과를 함께 말하면 아니다.
    private static var advice: Regex<Substring> {
        #/(?![^.!?\n]*(?:좋|개선|나아|낫|안심|예방|완치|효과|치료(?!제| ?(?:중|를 ?받))))[^.!?\n]*(?:(?:와|과|에게) ?(?:먼저 ?)?상담|섭취를 ?중단)[^.!?\n]*/#
    }
    /// 주의사항처럼 보여도 효과를 내세우는 말.
    private static var praise: Regex<Substring> { #/좋은|좋아|개선|나아|안심|예방|완치|효과|치료(?!제| ?(?:중|를 ?받))/# }

    private static func plainCaution(_ line: String) -> String { line.replacing(#/^(섭취 ?시 ?)?주의 ?사항 ?: ?/#, with: "") }

    /// 인정 문구와 주의사항, 상품명, 의약품이 아니라는 안내를 뺀 나머지 글. 띄어쓰기와 말끝(있음, 있어요)이 달라도 같은 문구로 본다.
    private func rest(_ text: String) -> String {
        let quotes = functions.flatMap(Self.claims).map { $0.replacing(#/(음|습니다|어요|줌|줍니다|줘요|함)?\.?$/#, with: "") } + cautions.map(Self.plainCaution) + [name]
        // 아픈 사람에게 상담을 권하는 주의 문장은 효능을 말하는 것이 아니므로 그대로 둔다.
        let plain = text.replacingOccurrences(of: "*", with: "").replacing(Self.advice, with: " ").replacing(#/질병의 ?예방 ?(과|및|·)? ?치료를 ?위한 ?의약품이 ?아/#, with: " ")
        return quotes.filter { !$0.isEmpty }.sorted { $0.count > $1.count }.reduce(plain) { text, quote in
            let pattern = quote.filter { !$0.isWhitespace }.map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: "\\s*")
            return text.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
    }

    /// "엠에스엠: 관절 및 …"에서 성분 이름을 떼고, 한 줄에 이어 적은 기능성 내용을 하나씩 나눈다.
    private static func claims(_ line: String) -> [String] {
        var claims: [String] = [], part = ""
        for piece in (line.split(separator: ":", maxSplits: 1).last.map(String.init) ?? line).components(separatedBy: ",") {
            part += (part.isEmpty ? "" : ",") + piece
            if piece.contains(approved) { claims.append(part.trimmed); part = "" }
        }
        return claims
    }

    /// "엠에스엠: 관절 및 …"의 "엠에스엠: ". 없으면 빈 말.
    private static func ingredient(_ line: String) -> String {
        let parts = line.split(separator: ":", maxSplits: 1)
        return parts.count == 2 ? "\(String(parts[0]).trimmed): " : ""
    }

    private func found(_ words: [Regex<Substring>], in text: String) -> [String] {
        Self.unique(words.flatMap { text.matches(of: $0).map { String($0.output).trimmed } })
    }
    private static func unique(_ words: [String]) -> [String] { words.reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }

    /// 광고에 쓰면 안 되는 말.
    func banned(in text: String) -> [String] { found([Self.always, Self.illness] + (kind == .general ? [Self.posing] : []), in: rest(text)) }
    /// 판매자가 적은 인정 문구를 벗어나 몸에 좋다고 읽힐 수 있는 말.
    func loose(in text: String) -> [String] { found([Self.body], in: rest(text)) }

    /// 고친 뒤에도 금지 표현이 남은 문장을 뺀다.
    func withoutBanned(_ text: String) -> String {
        guard !banned(in: text).isEmpty else { return text }
        return text.components(separatedBy: "\n").compactMap { line in
            guard !banned(in: line).isEmpty else { return line }
            let left = line.replacing(#/([.!?])\s+/#) { "\($0.output.1)\n" }.split(separator: "\n").map(String.init).filter { banned(in: $0).isEmpty }.joined(separator: " ")
            return left.isEmpty ? nil : left
        }.joined(separator: "\n")
    }

    /// AI 없이 만들 때 그대로 옮겨도 되는 특징만 남긴다.
    static func safe(_ info: ProductInfo) -> ProductInfo {
        guard let food = HealthFood(info) else { return info }
        var info = info
        info.features = info.featureLines.filter { food.cautions.contains($0) || (food.banned(in: $0) + food.loose(in: $0)).isEmpty }.joined(separator: "\n")
        info.found = []
        return info
    }

    static let safeScene = "The same product as the clear hero on a bright, tidy dining table beside one plain glass of water, soft even daylight, front view"

    /// 광고 규정에 걸릴 장면을 식탁 위 장면으로 바꾼다.
    func safe(scene: String) -> String { Self.isRisky(scene: scene) ? Self.safeScene : scene }

    /// 상품을 추천하거나 몸이 좋아졌다고 말하는 것처럼 보이는 자세.
    static func isPosing(act: String) -> Bool {
        act.contains(#/(?i)\bthumbs?[- ]up\b|\b(?:on|over|to|touching|rubbing|patting) (?:the|her|his|their|one)? ?(?:chest|heart|stomach|belly|tummy|abdomen|neck|throat|knees?|lower back|waist)\b|\bflexing\b/#)
    }

    /// 전문가가 권하거나 아픈 사람이 나오는 것으로 보이는 이미지 장면.
    static func isRisky(scene: String) -> Bool {
        scene.contains(#/(?i)\b(bathrooms?|toilets?|restroom|doctors?|physicians?|pharmacists?|nurses?|scientists?|researchers?|professors?|lab coats?|white coats?|white gowns?|stethoscope|hospital|clinic|pharmacy|drugstore|laboratory|anatom\w*|x-ray|skeleton|in pain|painful|before and after)\b/#)
    }
}

// MARK: AI에 보내는 말

extension HealthFood {
    static let sceneRule = "먹는 영양 상품이면 의사, 약사, 흰 가운, 병원, 약국, 실험실, 화장실, 몸속 그림, 아파하는 모습, 먹기 전과 후의 비교를 절대 넣지 않습니다. 법으로 금지된 광고가 됩니다. 엄지를 들거나 가슴, 배, 목, 무릎에 손을 얹은 사람도 추천이나 효과로 보이므로 넣지 않습니다."

    var rules: String {
        let function = functions.isEmpty
            ? "- 이 상품은 \(kind == .general ? "건강기능식품이 아닙니다. \"영양제\", \"기능성\"이라고 부르지 않습니다. " : "인정받은 기능성 문구가 적혀 있지 않습니다. ")몸의 부위, 건강, 미용, 피로, 나이에 좋다는 말을 어떤 식으로도 쓰지 않습니다. 판매자가 그런 말을 적었어도 옮기지 않습니다. 맛, 원료 이름, 양, 포장, 먹는 때와 방법으로만 씁니다."
            : """
            - 기능성은 아래 문구를 줄이거나 바꾸지 않고 그대로 옮길 때만 말할 수 있습니다. 한 줄이 한 문장이고, 말끝만 "~에 도움을 줄 수 있어요", "~에 필요해요", "~에 도움을 줘요"처럼 바꿉니다. 어느 성분의 기능성인지 알 수 있게 성분 이름을 그 문장에 함께 적습니다. 본문 한두 곳에만 쓰고, 제목, 자막, 음성, 짧은 항목에는 쓰지 않습니다.
            \(functions.flatMap { line in Self.claims(line).map { "  · \(Self.ingredient(line))\($0)" } }.joined(separator: "\n"))
            - 위 문구 밖에서는 몸의 부위(관절, 무릎, 눈, 장, 피부 등)나 상태(피로, 활력, 면역 등)를 말하지 않습니다. 고민을 말하는 문구, 쓰기 전과 후의 비교, 해시태그에서도 마찬가지입니다.
            """
        return """


        [먹는 영양 상품의 광고 규정] 법으로 정한 것이라 다른 모든 규칙보다 먼저입니다.
        \(function)
        - 병 이름, 증상, 통증, 예방, 치료, 회복, 효능, 부작용 없음, 약을 대신한다는 말을 쓰지 않습니다. 판매자가 적었어도 옮기지 않습니다.
        - 의사, 약사, 교수, 전문가의 추천이나 먹어 본 사람의 후기, 다른 상품보다 낫다는 말을 쓰지 않습니다. 약에 빗대지 않습니다. "복용"은 "섭취"로, "알약"은 "정"이나 "캡슐"로 씁니다.
        - 불편과 고민은 몸이 아니라 챙겨 먹는 일에서 찾습니다: 먹었는지 헷갈림, 몇 개를 먹는지 모름, 여러 통을 여는 번거로움, 며칠분인지, 식탁과 책상에 두는 자리. 답은 적혀 있거나 사진에 보이는 사실로만 씁니다.
        - 이미지 장면: \(Self.sceneRule) 사람이 먹는 장면은 물잔이 놓인 식탁에 앉은 평범한 어른으로 합니다.
        - checkItems에는 광고 심의, 건강기능식품 여부, 기능성 내용, 섭취 방법, 섭취 시 주의사항, 쓸 수 없어서 뺀 표현을 적지 않습니다. 앱이 따로 알립니다.

        """
    }
}

// MARK: 다 만든 문구에 하는 일

extension HealthFood {
    /// 판매자가 적은 기능성 내용, 섭취 방법, 주의사항을 상품 정보 표에 글자 그대로 넣는다.
    func complete(_ specs: [DetailCopy.Spec]) -> [DetailCopy.Spec] {
        let own = [("기능성 내용", functions), ("섭취 방법", directions), ("주의사항", cautions)].filter { !$0.1.isEmpty }
        let used = own.map { ["기능성 내용": "기능", "섭취 방법": "섭취"][$0.0] ?? "주의" }
        return specs.filter { spec in !used.contains { spec.label.contains($0) } && !own.contains { $0.1.contains(spec.value) } } + own.map { title, lines in
            .init(label: title, value: lines.map(Self.plainCaution).joined(separator: "\n"))
        }
    }

    /// 특징에 적으면 좋은데 빠진 것.
    private var missing: [String] {
        let amount = lines.contains { $0.contains(#/[0-9]\s*(정|캡슐|포|병|스틱|g|ml|개월|일분)/#) }
        guard kind != .general else { return amount ? [] : ["내용량"] }
        return [(kind == .unknown, "건강기능식품인지 일반식품인지"), (functions.isEmpty, "기능성 내용"), (directions.isEmpty, "1일 섭취량과 섭취 방법"),
                (cautions.isEmpty, "섭취 시 주의사항"), (!amount, "내용량")].filter(\.0).map(\.1)
    }

    /// 올리기 전에 확인할 내용. `text`는 다 만든 문구다.
    func notes(for text: String) -> [String] {
        func list(_ words: [String]) -> String { Self.unique(words).joined(separator: ", ") }
        var notes: [String] = []
        if kind != .general { notes.append("건강기능식품\(kind == .unknown ? "이면" : " 광고는") 올리기 전에 자율심의를 받아야 해요. 만든 문구와 이미지로 심의를 받고, 그 결과대로 고쳐서 올려 주세요.") }
        if !missing.isEmpty { notes.append("포장에 적힌 대로 특징에 적어 주세요: \(missing.joined(separator: ", ")).") }
        let own = lines.filter { !functions.contains($0) && !cautions.contains($0) }.flatMap { banned(in: $0) + loose(in: $0) }
        if !own.isEmpty { notes.append("특징에 적은 말 중 식품 광고에 쓸 수 없는 표현은 쓰지 않았어요: \(list(own)).") }
        let title = found([Self.always, Self.illness, Self.body], in: name)
        if !title.isEmpty { notes.append("상품명의 \"\(list(title))\"은 효과를 말하는 것으로 보일 수 있어요. 신고한 제품명과 같은지 확인해 주세요.") }
        return notes + warning(for: text)
    }

    private static let warningMark = "효과로 읽힐 수 있는 말이 문구에 있어요: "
    private func warning(for text: String) -> [String] {
        let left = Self.unique(banned(in: text) + loose(in: text))
        return left.isEmpty ? [] : ["\(Self.warningMark)\(left.joined(separator: ", ")). 인정받은 기능성이 아니면 지워 주세요."]
    }

    /// 판매자가 문구를 직접 고친 뒤 다시 만들 때, 전의 경고를 지우고 고친 문구로 다시 살핀다.
    static func rechecked(_ items: [String], text: String, info: ProductInfo, name: String) -> [String] {
        (HealthFood(info, name: name)?.warning(for: text) ?? []) + items.filter { !$0.hasPrefix(warningMark) }
    }
}

extension ShortsCopy {
    /// 건강기능식품이면 올릴 글 끝에 의약품이 아니라는 안내를 붙인다.
    mutating func addDisclaimer() {
        for path in [\ShortsCopy.youtubeDescription, \.instagramCaption] where !self[keyPath: path].contains(HealthFood.disclaimer) { self[keyPath: path] += "\n\n" + HealthFood.disclaimer }
    }
}
