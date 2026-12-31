import Foundation

/// 상세페이지의 CSS. 글씨 느낌과 모서리 모양에 따라 크기, 굵기, 둥근 정도가 달라진다.
enum DetailStyle {
    private static let gothic = "\"Apple SD Gothic Neo\",\"Noto Sans KR\",\"Malgun Gothic\",sans-serif"

    static func css(_ d: DetailCopy.Design, page: String, width: Int) -> String {
        let radius = ["sharp": 0, "round": 48][d.shape] ?? 20
        // 글씨 느낌: 크기, 앞말 굵기, 강조한 말 굵기, 자간, 글꼴.
        let type: (h1: Int, h2: Int, weight: Int, strong: Int, spacing: String, family: String) = switch d.type {
        case "impact": (100, 70, 800, 900, "-.05em", gothic)
        case "elegant": (76, 58, 400, 400, "-.03em", "AppleMyungjo,\"Nanum Myeongjo\",serif")
        case "modern": (86, 64, 300, 800, "-.045em", gothic)
        case "cute": (92, 66, 400, 400, "-.01em", "\"BM JUA\",\"BM Jua\",\"BMJUA\",\(gothic)")
        default: (86, 64, 500, 800, "-.04em", gothic)
        }
        // 한 페이지 안에서는 글자를 한쪽으로만 맞춘다.
        let look = d.look ?? .init(), center = d.look == nil ? d.type != "modern" : look.align == "center"
        let soft = min(max(radius, 0), 36)
        return """
        *{box-sizing:border-box;margin:0;padding:0}
        html{-webkit-print-color-adjust:exact;print-color-adjust:exact}
        body{width:\(width)px;margin:0 auto;background:\(page);font-family:\(gothic);font-size:31px;line-height:1.62;
          text-align:\(center ? "center" : "left");word-break:keep-all;overflow-wrap:anywhere;-webkit-font-smoothing:antialiased}
        section{padding:124px 60px;overflow:hidden;position:relative}
        img{display:block;width:100%;object-fit:cover}
        ul,ol{list-style:none}i,u{font-style:normal;text-decoration:none}
        h1,h2{font-family:\(type.family);font-weight:\(type.weight);letter-spacing:\(type.spacing);text-wrap:balance}
        h1{font-size:\(type.h1)px;line-height:1.2}h2{font-size:\(type.h2)px;line-height:1.3}
        .solid,h1 em,h2 em{font-weight:\(type.strong)}
        em{font-style:normal;font-weight:800;color:var(--hl)}
        /* 형광펜. 그러데이션으로 그리면 이미지로 바꿀 때 검게 나온다. */
        .body em,li em,p em{color:inherit;text-decoration:underline;text-decoration-color:var(--mk);text-decoration-thickness:.4em;text-underline-offset:-.22em;text-decoration-skip-ink:none}
        .body{margin-top:30px;color:var(--mute);text-wrap:pretty}.hero .body{font-size:35px;line-height:1.5}
        .body b{display:block;margin-bottom:8px;font-weight:700;color:var(--text)}
        .label{margin-bottom:20px;color:var(--hl);font-size:28px;font-weight:800;line-height:1.4}
        .bleed{padding:0}.bleed .text{padding:110px 56px 44px}.bleed.caption .text{padding:36px 56px 124px}
        .split{padding:0;display:grid;grid-template-columns:1fr 1fr;min-height:720px;text-align:left}
        .split .text{padding:80px 40px;align-self:center}.split .side{position:relative}.split .side img{position:absolute;inset:0;height:100%}
        .split h2{font-size:\(type.h2 * 4 / 5)px}.split .body{font-size:28px}
        .split.hero{min-height:1040px}.split.hero h1{font-size:\(type.h1 * 4 / 5)px}
        .overlap{padding:0 0 110px}.overlap .card{position:relative;margin:-56px 46px 0;padding:70px 50px;border-radius:\(radius)px}
        .frame{padding:0 0 124px}.frame .text{padding:124px 60px 60px}.frame>img{width:calc(100% - 120px);margin:0 60px;border-radius:\(soft)px}
        .circle img{width:640px;max-width:100%;margin:64px auto 0;border-radius:50%;border:14px solid var(--mk)}
        .slant{padding:0 0 110px}.slant .text{padding:124px 60px 60px}.slant img{clip-path:polygon(0 7%,100% 0,100% 93%,0 100%)}
        .set{display:grid;gap:52px 20px;margin-top:64px}.many .set{grid-template-columns:1fr 1fr}.odd .set figure:first-child{grid-column:1/-1}
        .set img{border-radius:\(soft)px}
        figcaption{margin-top:20px;font-size:30px;font-weight:700;line-height:1.4}
        .statement{padding:150px 60px}.statement h2{font-size:\(type.h2 * 12 / 10)px}.statement ul{margin-top:36px;font-weight:700}
        .plain{padding:124px 60px}
        .grid{display:grid;grid-template-columns:1fr 1fr;gap:18px;margin-top:60px}
        .grid div{padding:40px 30px;border-radius:\(soft)px;background:var(--card);font-size:34px;font-weight:800;line-height:1.36}
        .grid i{display:block;margin-bottom:14px;color:var(--hl);font-size:28px}.grid small{display:block;margin-bottom:4px;font-size:27px;font-weight:600;color:var(--mute)}
        .odd .grid div:first-child{grid-column:1/-1}
        .steps ol,.checks ul{margin-top:60px;display:grid;gap:16px;text-align:left}
        .steps li,.checks li{display:flex;align-items:center;gap:26px;padding:30px 34px;border-radius:\(soft)px;background:var(--card);font-size:33px;font-weight:700;line-height:1.4}
        .steps li b,.checks li i{flex:none;width:58px;height:58px;border-radius:50%;background:var(--hl);color:var(--hlt);font-size:31px;font-weight:900;line-height:58px;text-align:center}
        .say{width:fit-content;max-width:82%;margin-top:24px;padding:28px 38px;border-radius:38px 38px 38px 6px;font-size:33px;font-weight:700;line-height:1.42;text-align:left}
        .talk{margin-top:56px}
        .say:nth-of-type(even){margin-left:auto;border-radius:38px 38px 6px 38px}
        .stickers>div{margin-top:56px;display:flex;flex-wrap:wrap;gap:18px;justify-content:\(center ? "center" : "flex-start")}
        .stickers span{padding:20px 36px;border-radius:99px;border:3px solid var(--hl);background:var(--card);font-size:34px;font-weight:800;line-height:1.3}
        .vs{display:grid;grid-template-columns:1fr 1fr;gap:14px 0;margin-top:60px;text-align:center;line-height:1.4}
        .vs p{padding:22px 10px;font-size:29px;font-weight:700;color:var(--mute)}.vs p:nth-child(even){color:var(--hl);font-weight:800}
        .vs div{display:grid;place-content:center;min-height:132px;padding:24px 40px;background:var(--card);font-size:30px;font-weight:600;color:var(--mute);position:relative;border-radius:\(min(soft, 24))px 0 0 \(min(soft, 24))px}
        .vs div:nth-child(even){background:var(--hl);color:var(--hlt);font-weight:800;border-radius:0 \(min(soft, 24))px \(min(soft, 24))px 0}
        .vs div:nth-child(even)::before{content:"›";position:absolute;left:-28px;top:50%;width:56px;height:56px;margin-top:-28px;border-radius:50%;background:#fff;color:#222;font-size:40px;font-weight:700;line-height:48px;box-shadow:0 0 0 2px var(--line)}
        .vs em,.hero p em,.say em,.marks em{color:inherit;text-decoration:none}
        .number ul{margin-top:50px}.number li{padding:44px 0;border-top:2px solid var(--line)}.number li:last-child{padding-bottom:0}
        .number span{display:block;font-size:32px;font-weight:700}.number li b{display:block;margin-top:6px;font-size:52px;font-weight:800;line-height:1.15;color:var(--hl)}
        .number u{font-size:136px;font-weight:900;letter-spacing:-.05em}
        .marks{padding:44px 24px;display:flex}.marks span{flex:1;padding:4px 10px;text-align:center;font-size:28px;font-weight:700;line-height:1.36}
        .marks i{display:block;width:44px;height:44px;margin:0 auto 16px;border-radius:50%;background:var(--hl);color:var(--hlt);font-size:24px;line-height:44px}
        .no{display:inline-block;margin-bottom:26px;padding:10px 26px;border-radius:99px;background:var(--hl);color:var(--hlt);font-size:26px;font-weight:800;line-height:1.35;letter-spacing:.04em}
        .point img{margin:60px 0 52px;border-radius:\(soft)px}.point .body{margin-top:0}.point h2+.body{margin-top:34px}
        .ticks{margin-top:44px;padding:30px 36px;border-radius:\(soft)px;background:var(--card);text-align:left}
        .ticks li{display:flex;gap:18px;align-items:flex-start;padding:10px 0;font-size:31px;font-weight:700;line-height:1.42}
        .ticks i{flex:none;margin-top:2px;width:40px;height:40px;border-radius:50%;background:var(--hl);color:var(--hlt);font-size:23px;line-height:40px;text-align:center}
        .pair{display:grid;grid-template-columns:1fr 1fr;gap:44px 20px;margin-top:60px}.gallery.odd .pair figure:first-child{grid-column:1/-1}
        .pair img{border-radius:\(soft)px}
        .worn figure{margin-top:60px}.worn img{border-radius:\(soft)px}.worn figcaption{font-size:33px}
        .process>div{margin-top:60px}.process img{border-radius:\(soft)px}.process figcaption{display:flex;gap:18px;align-items:center;justify-content:center;font-size:34px;font-weight:700}
        .process figcaption b{flex:none;width:56px;height:56px;border-radius:50%;background:var(--hl);color:var(--hlt);font-size:30px;line-height:56px;text-align:center}.process .next{display:block;margin:34px 0;color:var(--hl);font-size:34px;font-style:normal;text-align:center}
        .row{display:grid;grid-template-columns:1fr 1fr;gap:42px;align-items:center;margin-top:56px;text-align:left}.row:nth-of-type(even) img{order:2}
        .row img{border-radius:\(soft)px}.row b{color:var(--hl);font-size:30px;font-weight:900}.row h3{margin-top:4px;font-size:40px;font-weight:800;line-height:1.35}.row p{margin-top:12px;font-size:29px;line-height:1.55;color:var(--mute)}
        .chart{position:relative;margin-top:64px}.size .chart img{position:absolute;top:0;margin:0}.chart svg{position:absolute;left:0;top:0;overflow:visible;fill:none;stroke:var(--hl);stroke-width:4;stroke-linecap:round}
        .chart p{position:absolute;font-size:38px;font-weight:800;line-height:1.25;letter-spacing:-.02em}.chart small{display:block;font-size:26px;font-weight:600;color:var(--mute)}
        .size li{text-align:center}.size img{width:600px;margin:44px auto 0}
        .size ul{display:flex;flex-wrap:wrap;justify-content:\(center ? "center" : "flex-start");gap:16px;margin-top:44px}
        .size li{min-width:200px;padding:26px 30px;border:2px solid var(--line);border-radius:\(min(soft, 24))px;line-height:1.35}
        .size li span{display:block;font-size:26px;color:var(--mute)}.size li b{font-size:42px;font-weight:800}
        .qa{margin-top:20px;padding:36px 38px;border-radius:\(soft)px;background:var(--card);text-align:left}.faq h2{margin-bottom:56px}
        .qa h3{display:flex;gap:16px;font-size:33px;line-height:1.42;font-weight:800}.qa h3 b{color:var(--hl);font-weight:900}.qa p{margin-top:12px;font-size:30px;color:var(--mute)}
        .faq h2,.spec h2,.ship h2{font-size:54px}
        table{width:100%;border-collapse:collapse;margin-top:52px;font-size:29px;border-bottom:1px solid var(--line)}
        th,td{text-align:left;padding:25px 0;border-top:1px solid var(--line);vertical-align:top}
        th{width:200px;font-weight:600;color:var(--mute)}.info td{font-weight:700}
        .ship{padding-top:20px}.ship p{margin-top:28px;white-space:pre-line}
        .notice{padding:40px 60px 64px;font-size:21px;line-height:1.6;color:var(--mute)}
        .notice b{font-size:26px;color:var(--text)}
        \(shapes(soft: soft, center: center))
        """
    }

    /// 만들 때마다 달라지는 모양(`DetailCopy.Look`). 위의 기본 모양을 덮어쓴다.
    private static func shapes(soft: Int, center: Bool) -> String {
        let side = center ? "center" : "flex-start"
        return """
        .m-chips .marks{flex-wrap:wrap;gap:16px;justify-content:\(side);padding:56px 60px 20px}.m-chips .marks span{flex:none;padding:16px 30px;border:3px solid var(--hl);border-radius:99px;font-weight:800}.m-chips .marks i,.m-band .marks i{display:none}
        .m-lines .marks{display:block;padding:70px 60px 30px}.m-lines .marks span{display:flex;gap:22px;align-items:center;padding:26px 0;border-top:2px solid var(--line);font-size:36px;font-weight:800;text-align:left}.m-lines .marks span:last-child{border-bottom:2px solid var(--line)}.m-lines .marks i{margin:0;flex:none;text-align:center}
        .m-band .marks{padding:34px 20px}.m-band .marks span+span{border-left:2px solid var(--line)}
        .p-big .no,.p-side .no{display:block;margin:0 0 6px;padding:0;background:none;color:var(--hl);font-size:150px;font-weight:900;line-height:1;letter-spacing:-.05em}.p-side .no{font-size:104px}
        .p-side .two{display:grid;grid-template-columns:1.25fr 1fr;gap:36px;align-items:center;text-align:left;margin-bottom:44px}.p-side .flip .two img{order:2}.p-side .point img{margin:0}.p-side .point .two h2{font-size:52px}.p-side .two:not(:has(img)){display:block;text-align:inherit;margin-bottom:28px}
        .p-cover .point:has(img){padding-top:0}.p-cover .point img{width:calc(100% + 120px);margin:0 -60px 64px;border-radius:0}
        .p-card .point{padding:36px}.p-card .in{padding:76px 40px 60px;border-radius:\(max(soft, 12))px;background:var(--card)}.p-card .ticks{padding:0;background:none}
        .r-white section+section:not(.marks):not(.bleed):not(.split):not(.notice):not(.ship)::before{content:"";position:absolute;top:0;left:60px;right:60px;height:2px;background:var(--line)}
        .r-white section+section:is(.statement.plain,.cards,.steps,.bubbles,.stickers,.checks,.compare,.number,.info,.scenes,.worn,.detail,.process,.gallery,.circle),.r-soft section+section:is(.statement.plain,.cards,.steps,.bubbles,.stickers,.checks,.compare,.number,.info,.scenes,.worn,.detail,.process,.gallery,.circle){padding-top:84px;padding-bottom:84px}.r-soft .frame .text,.r-soft .slant .text{padding-top:84px}
        .f-bleed .frame>img{width:100%;margin:0;border-radius:0}.f-bleed .worn img,.f-bleed .process img{width:calc(100% + 120px);margin-left:-60px;border-radius:0}.f-bleed .frame{padding-bottom:0}
        .f-border .frame>img,.f-border .worn img,.f-border .set img,.f-border .pair img,.f-border .row img,.f-border .process img{border:12px solid #fff;outline:2px solid var(--line);border-radius:4px}
        .f-arch .frame>img,.f-arch .worn figure:nth-of-type(odd) img{border-radius:400px 400px \(soft)px \(soft)px}.f-arch .row img{border-radius:50%}
        .l-line .grid{gap:0}.l-line .grid div,.l-line .steps li,.l-line .checks li,.l-line .qa{background:none;border-radius:0;border-top:2px solid var(--line);padding-left:6px;padding-right:6px}.l-line .grid{grid-template-columns:1fr}.l-line .steps ol,.l-line .checks ul{gap:0}.l-line .qa{margin-top:0}
        .l-outline .grid div,.l-outline .steps li,.l-outline .checks li,.l-outline .qa{background:none;border:3px solid var(--hl)}
        .l-fill .grid div:nth-child(odd),.l-fill .steps li,.l-fill .checks li{background:var(--hl);color:var(--hlt)}.l-fill .grid div:nth-child(odd) i,.l-fill .grid div:nth-child(odd) small,.l-fill .grid div:nth-child(odd) em{color:inherit}.l-fill .steps li b,.l-fill .checks li i{background:var(--hlt);color:var(--hl)}
        .worn>.label,.detail>.label{justify-self:\(center ? "center" : "start")}
        .t-pill .label{display:table;\(center ? "margin-left:auto;margin-right:auto;" : "")padding:8px 24px;border-radius:99px;background:var(--hl);color:var(--hlt);font-size:25px}.t-pill .split .label{margin-left:0}
        .t-bar .label{display:table;\(center ? "margin-left:auto;margin-right:auto;" : "")padding:0 0 0 18px;border-left:8px solid var(--hl);line-height:1.2}.t-bar .split .label{margin-left:0}
        .t-under .label{display:table;\(center ? "margin-left:auto;margin-right:auto;" : "")padding-bottom:8px;border-bottom:4px solid var(--hl)}.t-under .split .label{margin-left:0}
        .g-zigzag .worn figure{width:76%}.g-zigzag .worn figure:nth-of-type(even){margin-left:auto}.g-zigzag.f-bleed .worn img{width:100%;margin-left:0}
        .g-lead .worn,.g-pair .worn{display:grid;grid-template-columns:1fr 1fr;gap:44px 20px;align-items:start}.g-lead .worn>:not(figure),.g-pair .worn>:not(figure){grid-column:1/-1;margin-bottom:-14px}.g-lead .worn figure,.g-pair .worn figure{margin-top:20px}.g-lead .worn figure:first-of-type,.g-lead .worn figure:last-of-type:nth-of-type(even),.g-pair .worn figure:last-of-type:nth-of-type(odd){grid-column:1/-1}
        .g-lead.f-bleed .worn img,.g-pair.f-bleed .worn img{width:100%;margin-left:0}.g-lead .worn figcaption,.g-pair .worn figcaption{font-size:29px}
        .d-big .row{display:block;text-align:\(center ? "center" : "left");margin-top:80px}.d-big .row img{border-radius:\(soft)px;margin-bottom:30px}.d-big .row+.row img{width:78%;\(center ? "margin-left:auto;margin-right:auto" : "")}
        .d-grid .detail{display:grid;grid-template-columns:1fr 1fr;gap:52px 24px;align-items:start}.d-grid .detail>:not(.row){grid-column:1/-1;margin-bottom:-24px}.d-grid .row{display:block;margin-top:24px}.d-grid .row img{margin-bottom:22px;border-radius:\(soft)px}.d-grid .row h3{font-size:34px}.d-grid .row p{font-size:27px}.d-grid .row:last-child:nth-of-type(odd){grid-column:1/-1}
        .d-card .row{gap:34px;margin-top:24px;padding:24px;border-radius:\(max(soft, 10))px;background:var(--card);grid-template-columns:.8fr 1fr}.d-card .row:nth-of-type(even) img,.d-side .row:nth-of-type(even) img{order:0}
        .d-side .row{grid-template-columns:240px 1fr;gap:36px;margin-top:0;padding:32px 0;border-top:2px solid var(--line)}.d-side .row:first-of-type{margin-top:56px}
        """
    }
}
