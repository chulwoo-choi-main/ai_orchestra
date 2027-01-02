import Foundation

/// 양식(`DetailFormat`)마다 다른 CSS와 바탕색. 기본 모양(`DetailStyle`) 뒤에 붙어 덮어쓴다.
enum FormatStyle {
    /// 구역의 바탕색 차례. 양식이 따로 정하지 않으면 nil이고, 무작위로 뽑은 차례를 쓴다.
    static func ground(_ format: String?, _ i: Int, _ p: DetailPalette) -> (calm: RGB, card: RGB)? {
        switch format {
        case "campaign": i % 4 == 1 ? (p.accent, p.accent.mixed(p.accent.textColor, 0.12)) : i % 4 == 3 ? (p.tint, p.page) : (p.page, p.surface)
        case "night": i % 3 == 1 ? (p.surface, p.page) : (p.page, p.surface)
        case "pop": [(p.page, p.tint), (p.tint, p.page), (p.pop, p.page)][i % 3]
        case "report": (p.page, p.surface)
        default: nil
        }
    }

    static func css(_ format: String?, soft: Int) -> String {
        guard let format, let own = styles[format] else { return "" }
        return shared(soft) + own
    }

    /// 새 구성의 기본 모양.
    private static func shared(_ soft: Int) -> String {
        """
        .stage{padding:110px 60px 0}.stage .show{position:relative;margin-top:56px;height:800px;display:flex;align-items:flex-end;justify-content:center}
        .stage .show::before{content:"";position:absolute;left:-60px;right:-60px;bottom:0;height:170px;background:var(--floor)}
        .stage .show::after{content:"";position:absolute;left:18%;right:18%;bottom:58px;height:44px;border-radius:50%;background:var(--shade)}
        .stage .show img{position:relative;z-index:1;width:auto;max-width:92%;max-height:720px;margin-bottom:78px;object-fit:contain}
        .spotlight .big{margin:34px 0 0;padding-bottom:.2em;font-weight:900;line-height:1;letter-spacing:-.06em;color:var(--hl);white-space:nowrap}.spotlight .big x-t{display:inline!important}.spotlight .big i{font-size:.46em;letter-spacing:-.03em;margin-left:.06em}
        .spotlight .what{font-size:36px;font-weight:800}.spotlight ul{margin-top:44px}.spotlight li{display:flex;justify-content:space-between;gap:30px;padding:24px 4px;border-top:2px solid var(--line);font-size:31px;text-align:left}.spotlight li b{font-weight:800;text-align:right}
        .meter ul{margin-top:60px;display:grid;gap:38px;text-align:left}.meter li p{display:flex;justify-content:space-between;align-items:baseline;gap:24px;font-size:33px;font-weight:700}.meter li b{font-size:46px;font-weight:900;color:var(--hl);letter-spacing:-.03em}
        .meter li div{margin-top:12px;height:30px;border-radius:\(soft > 0 ? 99 : 0)px;background:var(--card);overflow:hidden}.meter li i{display:block;height:100%;border-radius:inherit;background:var(--hl)}
        .tiles .mix{display:grid;grid-template-columns:1fr 1fr;gap:18px;margin-top:60px;text-align:left}.tiles .mix img{grid-column:1/-1;border-radius:\(soft)px}
        .tiles .mix div{min-height:190px;padding:34px 32px;border-radius:\(soft)px;background:var(--card);display:flex;flex-direction:column;justify-content:space-between;gap:16px;font-size:28px;font-weight:600;color:var(--mute)}.tiles .mix b{font-size:44px;font-weight:900;line-height:1.2;letter-spacing:-.03em;color:var(--text)}
        .tiles .mix div:nth-child(4n+2),.tiles .mix div:nth-child(4n+5){background:var(--hl);color:var(--hlt)}.tiles .mix div:nth-child(4n+2) b,.tiles .mix div:nth-child(4n+5) b{color:inherit}.tiles .mix div:last-child:nth-child(even){grid-column:1/-1;min-height:150px}
        .around .ring{display:grid;grid-template-columns:1fr 1.5fr 1fr;gap:54px 20px;align-items:center;margin-top:64px}.around .ring img{grid-column:2;grid-row:1/span 3;max-height:900px;object-fit:contain}
        .around .ring div{font-size:26px;line-height:1.45;color:var(--mute);padding-top:18px;border-top:4px solid var(--hl);text-align:left}.around .ring b{display:block;margin-bottom:8px;font-size:33px;font-weight:800;line-height:1.3;color:var(--text)}.around .ring .l{grid-column:1}.around .ring .r{grid-column:3}
        .reasons ol{margin-top:50px;text-align:left}.reasons li{display:grid;grid-template-columns:170px 1fr;gap:20px;align-items:start;padding:46px 0;border-top:2px solid var(--line)}.reasons li i{font-size:150px;font-weight:900;line-height:.86;letter-spacing:-.06em;color:var(--hl)}
        .reasons li b{display:block;font-size:43px;font-weight:800;line-height:1.35}.reasons li p{margin-top:12px;font-size:30px;color:var(--mute)}
        .marks em{text-decoration:none}

        """
    }

    private static let styles: [String: String] = [
        // 왼쪽 이름표, 오른쪽 글. 가는 줄로만 나눈다.
        "report": """
        .k-report section{padding:96px 60px}.k-report h1{font-size:82px;font-weight:700;line-height:1.24}.k-report h2{font-size:52px;font-weight:600;line-height:1.38}
        .k-report header{display:grid;grid-template-columns:180px 1fr;gap:0 30px;padding-top:26px;border-top:5px solid var(--text)}.k-report header>*{grid-column:2}.k-report header>.label{grid-column:1;grid-row:1;margin:10px 0 0;color:var(--text);font-size:27px}
        .k-report .body{font-size:30px}.k-report .split header,.k-report .stage header,.k-report .overlap .card header{display:block;border:0;padding:0}.k-report .split .label,.k-report .stage .label{margin-bottom:20px}
        .k-report .bleed,.k-report .frame,.k-report .overlap,.k-report .split{padding:0}.k-report .frame .text,.k-report .bleed .text{padding:96px 60px 56px}.k-report .frame{padding-bottom:30px}.k-report img{border-radius:0!important}
        .k-report .point .in{border-top:5px solid var(--text);padding-top:30px}.k-report .meter li div{height:16px;border-radius:0}.k-report .meter li{border-top:1px solid var(--line);padding-top:26px}.k-report .meter ul{gap:30px}
        .k-report .tiles .mix{gap:0}.k-report .tiles .mix div{background:none!important;color:var(--mute)!important;border-top:2px solid var(--line);border-radius:0;padding:28px 10px 28px 0}.k-report .tiles .mix b{color:var(--hl)!important}
        .k-report .number li b{font-size:40px}.k-report .number li{display:flex;justify-content:space-between;align-items:baseline;padding:20px 0}.k-report .number u{font-size:108px}.k-report .stage .show{height:720px}.k-report .stage .show::before{height:130px}
        """,
        // 꽉 찬 색과 아주 큰 글자.
        "campaign": """
        .k-campaign h1{font-size:138px;font-weight:900;line-height:1.06;letter-spacing:-.065em}.k-campaign h2{font-size:94px;font-weight:900;line-height:1.14;letter-spacing:-.06em}
        .k-campaign section{padding:130px 50px}.k-campaign .label{font-size:34px}.k-campaign .body{font-size:35px;line-height:1.5}.k-campaign .hero .body{font-size:39px;font-weight:600}
        .k-campaign .bleed,.k-campaign .frame,.k-campaign .slant,.k-campaign .overlap{padding:0}.k-campaign .bleed .text,.k-campaign .frame .text,.k-campaign .slant .text{padding:130px 50px 64px}.k-campaign .split h2{font-size:64px}.k-campaign .split{padding:0}
        .k-campaign .overlap .card{margin:0;border-radius:0;padding:80px 50px 120px;background:var(--bg)!important}.k-campaign .stage{padding:120px 50px 0}.k-campaign .stage .show{height:900px;margin-top:40px}.k-campaign .stage .show img{max-height:800px;max-width:100%}
        .k-campaign .point .no{font-size:220px}.k-campaign .point img{width:calc(100% + 100px)!important;margin-left:-50px!important}.k-campaign .spotlight{padding:170px 50px}.k-campaign .reasons li i{font-size:190px}.k-campaign .reasons li{grid-template-columns:200px 1fr;border-top-width:6px;border-color:var(--text)}.k-campaign .reasons li b{font-size:52px;font-weight:900}
        .k-campaign .marks{padding:40px 20px}.k-campaign .marks span{font-size:34px;font-weight:900}.k-campaign .meter li div{height:64px;border-radius:0}.k-campaign .meter li b{font-size:64px}.k-campaign .number u{font-size:210px}.k-campaign .faq h2,.k-campaign .spec h2,.k-campaign .ship h2{font-size:80px}
        """,
        // 사진이 먼저, 가늘고 큰 제목, 오른쪽으로 밀린 글.
        "magazine": """
        .k-magazine h1{font-size:112px;font-weight:300;line-height:1.14;letter-spacing:-.06em}.k-magazine h2{font-size:78px;font-weight:300;line-height:1.2;letter-spacing:-.055em}.k-magazine h1 em,.k-magazine h2 em,.k-magazine .solid{font-weight:500;color:var(--text)}.k-magazine .solid{font-weight:300}
        .k-magazine section{padding:150px 60px}.k-magazine .body{margin-left:33%;font-size:28px;line-height:1.75}.k-magazine .body b{font-size:31px}.k-magazine .label{color:var(--mute);font-size:25px;font-weight:600}
        .k-magazine .frame,.k-magazine .bleed,.k-magazine .overlap,.k-magazine .split{padding:0}.k-magazine .frame,.k-magazine .poster{display:flex;flex-direction:column-reverse}.k-magazine .frame .text{padding:60px 60px 150px}.k-magazine .bleed .text{padding:60px 60px 130px}
        .k-magazine .frame>img{width:calc(100% - 110px);margin:0 0 0 110px;border-radius:0}.k-magazine .frame.flip>img{margin:0 110px 0 0}.k-magazine .frame.hero>img{width:100%;margin:0}.k-magazine img{border-radius:0!important}
        .k-magazine .overlap .card{margin:-150px 0 0 110px;border-radius:0;padding:70px 60px 120px}.k-magazine .overlap .body,.k-magazine .split .body,.k-magazine .point .two+.body{margin-left:0}
        .k-magazine .no{font-weight:200!important}.k-magazine .reasons li i{font-weight:200}.k-magazine .spotlight .big{font-weight:200}.k-magazine .number u{font-weight:200}.k-magazine figcaption{font-size:25px;font-weight:500;color:var(--mute);text-align:left}
        .k-magazine .ticks{margin-left:33%;padding:0;background:none}.k-magazine .ticks i{display:none}.k-magazine .ticks li{border-top:1px solid var(--line);padding:18px 0;font-size:28px;font-weight:500}.k-magazine .tiles .mix div{background:none!important;color:var(--mute)!important;border-top:1px solid var(--text);border-radius:0;padding:24px 0}.k-magazine .tiles .mix b{color:var(--text)!important;font-weight:400}
        .k-magazine .statement{padding:220px 60px}.k-magazine .statement h2{font-size:92px}
        """,
        // 짙은 바탕에서 상품과 숫자만 빛난다.
        "night": """
        .k-night h1{font-size:94px;font-weight:500;line-height:1.2}.k-night h2{font-size:64px;font-weight:500;line-height:1.3}.k-night section{padding:150px 60px}.k-night .hero .body{font-size:32px}
        .k-night .bleed,.k-night .frame,.k-night .slant,.k-night .overlap,.k-night .split{padding:0}.k-night .bleed .text{padding:150px 60px 40px}.k-night .bleed.caption .text{padding:30px 60px 150px}.k-night .frame .text{padding:150px 60px 64px}
        .k-night .stage{padding:140px 60px 0}.k-night .stage .show{height:880px}.k-night .stage .show::before{display:none}.k-night .stage .show::after{left:-6%;right:-6%;bottom:-110px;height:300px}.k-night .stage .show img{max-height:780px;margin-bottom:84px}
        .k-night .spotlight{padding:210px 60px;text-align:center}.k-night .spotlight .label{margin-left:auto;margin-right:auto}.k-night .meter li div{height:10px}.k-night .meter li b{font-weight:500;font-size:54px}.k-night .spotlight .big,.k-night .number u,.k-night .reasons li i{font-weight:300}.k-night .reasons li i{font-size:120px}
        .k-night .tiles .mix{gap:2px}.k-night .tiles .mix div{border-radius:0;background:var(--card)!important;color:var(--mute)!important}.k-night .tiles .mix b{color:var(--hl)!important;font-weight:600}.k-night .overlap .card{margin:0;border-radius:0}
        """,
        // 구역마다 둥근 판.
        "bento": """
        .k-bento section{clip-path:inset(9px 20px round 52px);padding:92px 72px}.k-bento h1{font-size:88px;font-weight:800;line-height:1.16}.k-bento h2{font-size:60px;font-weight:800;line-height:1.26}.k-bento .body{font-size:29px}
        .k-bento .frame,.k-bento .bleed,.k-bento .overlap{padding:0}.k-bento .frame .text{padding:84px 72px 50px}.k-bento .frame>img{width:calc(100% - 88px);margin:0 44px 44px;border-radius:36px}.k-bento .split{padding:0 20px}.k-bento .overlap .card{margin:-70px 56px 0;border-radius:36px;padding:54px 44px}
        .k-bento .grid,.k-bento .tiles .mix{gap:14px}.k-bento .grid div,.k-bento .tiles .mix div,.k-bento .tiles .mix img{border-radius:34px}.k-bento .tiles .mix{margin-left:-28px;margin-right:-28px}.k-bento .stage .show::before{left:-72px;right:-72px}.k-bento .marks{padding:40px 50px}.k-bento .notice{clip-path:none}.k-bento .ship{padding-top:92px}
        .k-bento .spotlight .big{font-weight:800}.k-bento .point img{border-radius:36px}
        """,
        // 굵은 테두리와 단색 그림자.
        "pop": """
        .k-pop h1{font-size:112px;font-weight:900;line-height:1.14;letter-spacing:-.05em}.k-pop h2{font-size:74px;font-weight:900;line-height:1.22}.k-pop section{padding:110px 56px;border-bottom:6px solid #1c1c1c}.k-pop .body{font-weight:600}
        .k-pop .frame,.k-pop .overlap,.k-pop .bleed{padding:0 0 90px}.k-pop .frame .text{padding:110px 56px 50px}.k-pop .bleed{padding:0}
        .k-pop .frame>img,.k-pop .worn img,.k-pop .set img,.k-pop .pair img,.k-pop .row img,.k-pop .point img,.k-pop .circle img,.k-pop .tiles .mix img{border:6px solid #1c1c1c;box-shadow:12px 12px 0 #1c1c1c}.k-pop .frame>img{width:calc(100% - 124px);margin:0 68px 0 56px}.k-pop .overlap .card{border:6px solid #1c1c1c;box-shadow:12px 12px 0 #1c1c1c}
        .k-pop .grid div,.k-pop .steps li,.k-pop .checks li,.k-pop .qa,.k-pop .tiles .mix div,.k-pop .say,.k-pop .stickers span,.k-pop .p-card .in,.k-pop .ticks{border:5px solid #1c1c1c;box-shadow:8px 8px 0 #1c1c1c}.k-pop .grid,.k-pop .tiles .mix{gap:30px}.k-pop .set,.k-pop .pair{column-gap:34px}.k-pop .steps ol,.k-pop .checks ul{gap:30px}.k-pop .say{margin-top:34px}
        .k-pop .stickers span:nth-child(odd){transform:rotate(-4deg)}.k-pop .stickers span:nth-child(even){transform:rotate(3deg)}.k-pop .stickers>div{gap:34px 24px}.k-pop .label{transform:rotate(-3deg);border:5px solid #1c1c1c;box-shadow:6px 6px 0 #1c1c1c;font-size:29px!important}.k-pop .worn figure:nth-of-type(odd) img{transform:rotate(-1.5deg)}.k-pop .worn figure:nth-of-type(even) img{transform:rotate(1.5deg)}.k-pop .worn{padding-left:66px;padding-right:72px}
        .k-pop .p-card .point .in{border:6px solid #1c1c1c;box-shadow:12px 12px 0 #1c1c1c}.k-pop .meter li div{height:52px;border:5px solid #1c1c1c}.k-pop .reasons li{border-top:6px solid #1c1c1c}.k-pop .spotlight .big{transform:rotate(-3deg)}.k-pop .around .ring div{border:5px solid #1c1c1c;border-radius:22px;padding:18px;background:var(--card)}
        .k-pop .stage .show::before{border-top:6px solid #1c1c1c}.k-pop .notice,.k-pop .ship{border:0}
        """,
        // 넓은 여백과 작은 글자.
        "quiet": """
        .k-quiet section{padding:190px 90px}.k-quiet h1{font-size:62px;font-weight:600;line-height:1.34;letter-spacing:-.035em}.k-quiet h2{font-size:48px;font-weight:600;line-height:1.42;letter-spacing:-.03em}.k-quiet h1 em,.k-quiet h2 em{color:var(--text);font-weight:600}
        .k-quiet .body,.k-quiet .hero .body{font-size:27px;line-height:1.8}.k-quiet .body b{font-weight:500}.k-quiet .label{color:var(--mute);font-size:23px;font-weight:500}.k-quiet .frame,.k-quiet .bleed{padding:0}.k-quiet .frame .text{padding:190px 90px 80px}.k-quiet .bleed .text{padding:170px 90px 50px}.k-quiet .bleed.caption .text{padding:50px 90px 190px}.k-quiet .overlap,.k-quiet .split{padding:0}.k-quiet .overlap .card{border-radius:0;margin:0;padding:70px 90px 150px}
        .k-quiet .frame>img{width:calc(100% - 240px);margin:0 120px 150px;border-radius:0}.k-quiet img{border-radius:0!important}.k-quiet .worn figure{width:80%;margin-left:auto;margin-right:auto}.k-quiet figcaption{font-size:25px;font-weight:500;color:var(--mute)}
        .k-quiet .spotlight .big{font-weight:500;letter-spacing:-.05em;color:var(--text)}.k-quiet .meter li div{height:6px}.k-quiet .meter li p{font-size:28px;font-weight:500}.k-quiet .meter li b{font-size:34px;font-weight:600;color:var(--text)}.k-quiet .reasons li i{font-size:44px;font-weight:500;line-height:1.3}.k-quiet .reasons li{grid-template-columns:90px 1fr}.k-quiet .reasons li b{font-size:34px;font-weight:600}.k-quiet .reasons li p{font-size:26px}
        .k-quiet .tiles .mix div{background:var(--card)!important;color:var(--mute)!important;border-radius:0}.k-quiet .tiles .mix b{color:var(--text)!important;font-size:36px;font-weight:600}.k-quiet .no{font-size:30px!important;font-weight:600!important;letter-spacing:0!important}.k-quiet .stage .show::before{display:none}.k-quiet .stage .show::after{bottom:50px;height:34px}.k-quiet .stage .show{height:700px}.k-quiet .stage .show img{max-height:600px}
        .k-quiet .number u{font-size:96px;font-weight:500}.k-quiet .number li b{color:var(--text);font-weight:600;font-size:40px}.k-quiet .marks{padding:50px 30px}.k-quiet .marks span{font-size:25px;font-weight:500}.k-quiet .ticks{background:none}.k-quiet .ticks li{font-size:27px;font-weight:500}.k-quiet .faq h2,.k-quiet .spec h2,.k-quiet .ship h2{font-size:42px}.k-quiet .notice{padding:40px 90px 80px}.k-quiet .ship{padding-top:20px}
        """,
        // 인화한 사진과 말하듯 쓴 글.
        "diary": """
        .k-diary h1{font-size:80px;font-weight:700;line-height:1.28}.k-diary h2{font-size:54px;font-weight:700;line-height:1.4}.k-diary .body{font-size:30px;line-height:1.85}.k-diary section{padding:110px 70px}
        .k-diary .frame{display:flex;flex-direction:column-reverse;padding:90px 0 0}.k-diary .frame .text{padding:60px 90px 110px}.k-diary .frame>img{width:calc(100% - 180px);margin:0 90px}.k-diary .flip.frame>img{transform:rotate(1.6deg)}.k-diary .frame>img,.k-diary .worn figure,.k-diary .set figure,.k-diary .pair figure{transform:rotate(-1.4deg)}
        .k-diary .frame>img,.k-diary .point img{background:#fff;border:22px solid #fff!important;border-bottom-width:80px!important;outline:2px solid var(--line);border-radius:3px!important}
        .k-diary .worn figure,.k-diary .set figure,.k-diary .pair figure{padding:20px 20px 26px;background:#fff;outline:2px solid var(--line)}.k-diary .worn figure img,.k-diary .set img,.k-diary .pair img{border:0!important;outline:0!important;border-radius:0!important}.k-diary .worn figure:nth-of-type(even),.k-diary .set figure:nth-of-type(even),.k-diary .pair figure:nth-of-type(even){transform:rotate(1.8deg)}.k-diary figcaption{color:#333;font-size:27px;font-weight:600;text-align:center}
        .k-diary .bleed,.k-diary .overlap{padding:0}.k-diary .bleed .text{padding:110px 90px 40px}.k-diary .overlap{padding-bottom:110px}
        .k-diary .overlap .card{margin:-90px 90px 0;border-radius:4px;transform:rotate(-1deg);padding:54px 44px}.k-diary .reasons li i{font-size:90px;font-weight:700}.k-diary .reasons li{grid-template-columns:120px 1fr}.k-diary .tiles .mix div{border-radius:4px}.k-diary .circle img{border-color:#fff;outline:2px solid var(--line)}.k-diary .spotlight .big{font-weight:800}
        """,
    ]
}
