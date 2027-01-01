import CoreGraphics
import Foundation

/// 원래 상세페이지 HTML을 열어 두고, 고친 글자를 넣어 그 구역만 다시 그린다.
@MainActor
final class TextSheet {
    struct Drawn { let image: CGImage, layout: TextLayout }
    private struct Opened: Decodable { let texts: [PageText], layouts: [TextLayout], fonts: String }

    private let web: DetailWeb
    private(set) var texts: [Int: PageText] = [:]
    private(set) var heights: [Int] = []
    /// 새로 넣는 글자에 쓰는 페이지 본문의 폰트.
    private(set) var fonts = ""
    /// 아무것도 고치지 않은 구역의 배치.
    private let base: [TextLayout]
    /// 건강기능식품 페이지면 고친 글에도 쓸 수 없는 말이 있는지 본다.
    private(set) var health: HealthFood?

    /// `heights`는 저장된 구역 이미지의 높이이고, 글자를 고친 구역은 nil이다. 다르면 글자의 자리가 어긋나므로 열지 않는다.
    init(page: URL, width: Int, heights: [Int?]) async throws {
        web = DetailWeb(width: width)
        guard FileManager.default.fileExists(atPath: page.path) else { throw Self.unfit }
        try await web.open(page)
        let opened: Opened = try await web.ask(Self.setup)
        guard !opened.texts.isEmpty, opened.layouts.count == heights.count, zip(opened.layouts.map(\.height), heights).allSatisfy({ $1 == nil || $0 == $1 }) else { throw Self.unfit }
        base = opened.layouts
        fonts = opened.fonts
        self.heights = base.map(\.height)
        texts = Dictionary(uniqueKeysWithValues: opened.texts.map { ($0.id, $0) })
        health = HealthFood(ProductInfo(name: page.deletingPathExtension().lastPathComponent, features: opened.texts.map(\.text).joined(separator: "\n"), shipping: ""))
    }

    private static let unfit = AppError("이 페이지는 글자를 고칠 수 없어요. 만들 때의 HTML 파일이 없거나 내용이 달라졌어요.")

    /// 고친 글자를 넣고 `sections`의 자리를 잰다.
    func layouts(_ edits: [Int: TextEdit], of sections: [Int]) async throws -> [TextLayout] {
        var edits = edits
        // 새로 넣은 글자는 나머지를 먼저 고친 뒤 밀린 만큼 옮겨 놓는다.
        let own = edits.filter { $0.value.spot == nil }, spots = Set(edits.keys).subtracting(own.keys).sorted(), places = Array(Set(spots.map(PageText.section))).filter(base.indices.contains)
        if !own.isEmpty, !places.isEmpty {
            let moved = Dictionary(uniqueKeysWithValues: zip(places, try await apply(own, places)))
            for id in spots { if let spot = edits[id]?.spot, let new = moved[PageText.section(id)] { edits[id]?.spot?.y = Double(base[PageText.section(id)].moved(Int(spot.y), to: new)) } }
        }
        return try await apply(edits, sections)
    }

    /// 지금 보이는 구역에서 `row`에 있는 자리가 고치기 전에는 어디였는지.
    func original(_ row: Int, _ section: Int, now: TextLayout?) -> Int { now?.moved(row, to: base[section]) ?? row }

    private func apply(_ edits: [Int: TextEdit], _ sections: [Int]) async throws -> [TextLayout] {
        let data = try JSONEncoder().encode(Dictionary(uniqueKeysWithValues: edits.map { (String($0.key), $0.value) }))
        let found: [TextLayout] = try await web.ask("return window.sheet.apply(JSON.parse(edits), sections)", ["edits": String(decoding: data, as: UTF8.self), "sections": sections])
        for (section, layout) in zip(sections, found) { heights[section] = layout.height }
        return found
    }

    func draw(_ edits: [Int: TextEdit], section: Int) async throws -> Drawn {
        guard let layout = try await layouts(edits, of: [section]).first else { throw AppError("고친 글자를 그리지 못했어요.") }
        let top = heights[..<section].reduce(0, +)
        return Drawn(image: try await web.picture(top..<(top + layout.height), total: heights.reduce(0, +)), layout: layout)
    }

    /// 고친 글자가 들어간 HTML.
    func html(_ edits: [Int: TextEdit]) async throws -> String {
        _ = try await layouts(edits, of: [])
        return try await web.ask("return window.sheet.html()")
    }

    /// 글자를 덩어리로 나눈다. 한 요소 안에서 이어지는 글자, 강조(em), 큰 숫자(u), 줄바꿈이 한 덩어리다.
    private static let setup = #"""
    const inline = new Set(['EM', 'U', 'BR']), units = new Map(), sections = [...document.querySelectorAll('section')];
    const blank = n => n.nodeName === 'BR' || !n.textContent.trim();
    const hex = c => '#' + (c.match(/[\d.]+/g) || [0, 0, 0]).slice(0, 3).map(v => Math.round(+v).toString(16).padStart(2, '0')).join('');
    const read = (nodes, keep) => nodes.map(n => n.nodeName === 'BR' ? '\n' : n.nodeName === 'EM' ? '*' + n.textContent + '*' : keep ? n.textContent : n.textContent.replace(/\s+/g, ' ')).join('').trim();
    const walk = (el, found) => {
      let run = [];
      const close = () => {
        while (run.length && blank(run[0])) run.shift();
        while (run.length && blank(run[run.length - 1])) run.pop();
        if (run.length) found.push({ parent: el, nodes: run });
        run = [];
      };
      for (const n of [...el.childNodes]) {
        if (n.nodeType === 3 || inline.has(n.nodeName)) run.push(n);
        else if (n.nodeType === 1) { close(); if (n.nodeName.toLowerCase() !== 'svg') walk(n, found); }
      }
      close();
    };
    const texts = [];
    sections.forEach((s, i) => {
      const found = [];
      walk(s, found);
      found.slice(0, 900).forEach((u, k) => {
        const id = i * 1000 + k, look = getComputedStyle(u.parent), em = u.nodes.find(n => n.nodeName === 'EM');
        u.sole = [...u.parent.childNodes].every(n => u.nodes.includes(n) || blank(n));
        u.style = u.parent.getAttribute('style');
        u.live = u.nodes;
        u.digits = u.nodes.some(n => n.nodeName === 'U');
        u.size = parseFloat(look.fontSize);
        // 고른 폰트에 없는 글자(영문 폰트의 한글)는 원래 폰트로 보인다.
        u.family = look.fontFamily;
        u.mark = document.createComment('');
        u.parent.insertBefore(u.mark, u.nodes[0]);
        units.set(id, u);
        const color = hex(look.color), accent = em ? hex(getComputedStyle(em).color) : color;
        texts.push({ id, text: read(u.nodes, look.whiteSpace.startsWith('pre')), size: u.size, color, accent: accent === color ? null : accent, weight: Math.round(+look.fontWeight) || 400, italic: look.fontStyle !== 'normal', fonts: u.family });
      });
    });
    const build = (text, digits) => text.split('\n').flatMap((line, n) => {
      const parts = line.split(/\*([^*]+)\*/).flatMap((part, k) => {
        if (!part) return [];
        if (k % 2) { const em = document.createElement('em'); em.textContent = part; return [em]; }
        return part.replaceAll('*', '').split(digits ? /([0-9][0-9.,~]*)/ : /(?!)/).map((t, d) => {
          if (d % 2 === 0) return document.createTextNode(t);
          const u = document.createElement('u'); u.textContent = t; return u;
        });
      });
      return n ? [document.createElement('br'), ...parts] : parts;
    });
    const put = (u, nodes) => {
      u.live.forEach(n => n.remove());
      let after = u.mark;
      nodes.forEach(n => { after.after(n); after = n; });
      u.live = nodes;
    };
    const set = (u, e) => {
      if (u.sole) { if (u.style === null) u.parent.removeAttribute('style'); else u.parent.setAttribute('style', u.style); }
      if (!e) { if (u.on) put(u, u.nodes); u.on = false; return; }
      u.on = true;
      const text = e.text == null ? null : e.text.trim(), nodes = text === null ? u.nodes.map(n => n.cloneNode(true)) : build(text, u.digits);
      let box = u.parent;
      if (u.sole) put(u, nodes);
      else { box = document.createElement('x-t'); box.style.display = 'block'; box.append(...nodes); put(u, text === '' ? [] : [box]); }
      // 표나 칸에서 하나만 없애면 뒤의 칸이 당겨져 줄이 어긋나므로 빈칸으로 둔다.
      if (u.sole && text === '' && !['TD', 'TH'].includes(box.nodeName) && getComputedStyle(box.parentElement).display !== 'grid') box.style.display = 'none';
      if (e.size) {
        nodes.filter(n => n.nodeName === 'U').forEach(n => { n.style.fontSize = parseFloat(getComputedStyle(n).fontSize) * e.size / u.size + 'px'; });
        box.style.fontSize = e.size + 'px';
      }
      if (e.color) box.style.color = e.color;
      if (e.font) box.style.fontFamily = JSON.stringify(e.font) + ', ' + u.family;
      if (e.italic != null) box.style.fontStyle = e.italic ? 'italic' : 'normal';
      if (e.weight) box.style.fontWeight = e.weight;
      nodes.filter(n => n.nodeType === 1).forEach(n => {
        if (e.weight) n.style.fontWeight = e.weight;
        if (e.italic != null) n.style.fontStyle = 'inherit';
        if (e.accent && n.nodeName === 'EM') n.style.color = e.accent;
      });
    };
    // 새로 넣은 글자는 구역 맨 앞에 띄워 놓아 다른 요소의 자리를 바꾸지 않는다.
    const added = new Map();
    const add = (id, e) => {
      const s = sections[Math.floor(id / 1000)], text = (e.text || '').trim();
      if (!s || !text) return;
      const box = document.createElement('x-add'), spot = e.spot;
      box.append(...build(text, false));
      box.style.cssText = 'position:absolute;z-index:50;display:block;box-sizing:border-box;width:max-content;max-width:calc(100% - 24px);margin:0;padding:0;text-align:left;line-height:1.35;letter-spacing:-.02em;word-break:keep-all;overflow-wrap:anywhere;font-style:normal';
      box.style.fontSize = (e.size || spot.size) + 'px';
      box.style.color = e.color || spot.color;
      box.style.fontWeight = e.weight || 400;
      if (e.font) box.style.fontFamily = JSON.stringify(e.font) + ', ' + getComputedStyle(s).fontFamily;
      if (e.italic) box.style.fontStyle = 'italic';
      box.querySelectorAll('em').forEach(n => { n.style.cssText = 'font-style:inherit;text-decoration:none;background:none'; n.style.fontWeight = Math.max(800, e.weight || 0); n.style.color = e.accent || spot.accent; });
      box.style.left = box.style.top = '0px';
      s.prepend(box);
      added.set(id, box);
    };
    // 이미지는 구역마다 자르므로 구역 밖으로 나가지 않게 한다.
    const settle = (id, e) => {
      const box = added.get(id);
      if (!box) return;
      const s = sections[Math.floor(id / 1000)], area = s.getBoundingClientRect(), r = box.getBoundingClientRect();
      const x = Math.max(0, Math.min(e.spot.x, area.width - r.width)), y = Math.max(0, Math.min(e.spot.y, area.height - r.height));
      box.style.left = x + 'px'; box.style.top = y + 'px';
    };
    // 구역 경계가 소수점이면 이미지 사이에 선이 보이므로 높이를 정수로 맞춘다.
    const fit = s => { s.style.height = ''; const h = Math.ceil(s.getBoundingClientRect().height); s.style.height = h + 'px'; return h; };
    const measure = i => {
      const s = sections[i], height = fit(s), top = s.getBoundingClientRect().top, boxes = [], marks = [];
      for (const el of s.querySelectorAll('*')) {
        if (inline.has(el.nodeName) || ['X-T', 'X-ADD'].includes(el.nodeName) || el.closest('svg')) continue;
        const r = el.getBoundingClientRect(), shown = r.width > 0 && r.height > 0;
        marks.push(shown ? Math.max(0, r.top - top) : -1, shown ? Math.max(0, r.bottom - top) : -1);
      }
      for (const [id, u] of units) {
        if (Math.floor(id / 1000) !== i || !u.live.length) continue;
        const range = document.createRange();
        range.setStartBefore(u.live[0]); range.setEndAfter(u.live[u.live.length - 1]);
        const r = range.getBoundingClientRect();
        if (r.width > 0 && r.height > 0) boxes.push({ id, x: r.left, y: r.top - top, w: r.width, h: r.height });
      }
      for (const [id, box] of added) {
        const r = box.getBoundingClientRect();
        if (Math.floor(id / 1000) === i) boxes.push({ id, x: r.left, y: r.top - top, w: r.width, h: r.height });
      }
      return { height, boxes, marks };
    };
    window.sheet = {
      apply(edits, list) {
        added.forEach(box => box.remove());
        added.clear();
        for (const [id, u] of units) if (u.on || edits[id]) set(u, edits[id]);
        const news = Object.entries(edits).filter(([, e]) => e.spot).map(([id, e]) => [+id, e]).sort((a, b) => a[0] - b[0]);
        news.forEach(([id, e]) => add(id, e));
        new Set(news.map(([id]) => Math.floor(id / 1000))).forEach(i => { if (sections[i]) fit(sections[i]); });
        news.forEach(([id, e]) => settle(id, e));
        return JSON.stringify(list.map(measure));
      },
      html() {
        const page = document.documentElement.cloneNode(true), notes = document.createTreeWalker(page, NodeFilter.SHOW_COMMENT), old = [];
        while (notes.nextNode()) old.push(notes.currentNode);
        old.forEach(n => n.remove());
        page.querySelectorAll('section').forEach(s => { s.style.height = ''; });
        return JSON.stringify('<!DOCTYPE html>\n' + page.outerHTML);
      }
    };
    return JSON.stringify({ texts, fonts: getComputedStyle(document.body).fontFamily, layouts: sections.map((_, i) => measure(i)) });
    """#
}
