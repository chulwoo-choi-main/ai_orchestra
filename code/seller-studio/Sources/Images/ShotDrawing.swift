import CoreGraphics

/// 장면 하나를 모델에 맡기기.
extension ShotPainter {
    /// 사진 속 상품을 그대로 두고 배경만 그릴 장면인지. 먹는 모습은 봉지가 아니라 담긴 음식을 보여 주므로, 음식만 찍은 사진이 따로 있으면 새로 그린다.
    func keeps(_ i: Int) -> Bool { !printed.isEmpty && !(shots[i].action == .eat && look?.hasPlain == true) }

    /// 오린 상품을 고르는 차례. 다시 그릴 때는 다른 사진에서 오린 것을 쓴다. 오린 것에 흠이 있었으면 같은 것으로는 또 떨어진다.
    private func turn(_ i: Int) -> Int { i + tries[i] - 1 }

    /// 이 장면에 그대로 놓을, 사진에서 오린 상품. 여러 상품이 찍힌 사진이면 이 장면에서 고른 상품이다.
    func cutout(_ i: Int) -> Cutout? {
        guard let look, !cutouts.isEmpty else { return nil }
        guard !look.items.isEmpty else { return cutouts[turn(i) % cutouts.count] }
        let item = look.pick(shots[i].scene, turn: i, solo: true).item
        return cutouts.first { $0.item == item }
    }

    func job(_ i: Int, _ scene: String) -> ImageEngine.Job {
        if keeps(i) || pinned.contains(i) {
            let shot = shots[i], size = shot.pixels, stage = (cutout(i)?.product ?? printed[turn(i) % printed.count]).stage(size.0, size.1, space: shot.space, small: shot.small, turn: shot.solo && shot.person == nil ? 0 : i, person: shot.person != nil)
            return ImageEngine.Job(scene: scene, space: "", width: stage.width, height: stage.height, dark: shot.dark, person: shot.person, empty: shot.isEmpty, printed: stage)
        }
        let shot = shots[i], size = shot.pixels, chosen = look?.pick(scene, turn: i, solo: shot.solo), wanted = chosen?.scene ?? scene
        // 색 이름이 없으면 회색으로 바래고, "slate blue"처럼 자세히 적어도 바랜다. 큰 색 이름만 넣어 그리고 진한 정도는 나중에 맞춘다.
        let scene = color?.family.map { name in
            wanted.replacing(#/^The same ((light|dark|deep|pale|soft|bright|muted|matte|glossy|navy|green|blue|purple|gray|grey|mint|olive|teal|slate|denim|sky|steel|dusty)([- ](?=\w)))*/#) { _ in "The same \(name) " }
        } ?? wanted
        let spare = !shot.solo && shot.person == nil && shot.action != .eat && ImageEngine.hasPerson(scene) ? size.1 / 7 / 16 * 16 : 0
        return ImageEngine.Job(scene: scene, space: shot.space, width: size.0, height: size.1 + spare, item: chosen?.item, spare: spare, part: shot.part, action: shot.action, dark: shot.dark, person: shot.person, empty: shot.isEmpty)
    }

    /// 그린 이미지를 받아 얼굴 쪽을 자르고 색을 맞춘다.
    static func finished(_ number: Int, spare: Int = 0, color: RGB?, person: Bool = false, painter: ImageEngine.Painter) async throws -> CGImage? {
        let image = try await painter.image(number).map { ImageEngine.headless($0, spare: spare) }
        guard let color, let image else { return image }
        // 옅은 색은 살갗과 비슷해서, 사람이나 손이 보이는 장면은 손대지 않는다.
        return color.saturation < 0.35 && color.saturation > 0.08 && color.luminance > 0.3 ? (person ? image : image.matched(to: color)) : image.toned(to: color)
    }

    /// 다시 그릴 장면. 검사에서 받은 더 쉬운 장면(`fix`)으로 바꾸고, 쓸 수 없으면 처음 장면이나 가장 단순한 장면으로 그린다.
    private func scene(_ i: Int, fix: String) -> String {
        let shot = shots[i], first = jobs[i].scene, usable = !fix.isEmpty && !fix.contains(#/[가-힣]/#) && !(shot.isEmpty && Illustrator.showsPerson(fix))
        // 가까이 찍은 장면은 전체 모습으로 바꾸지 않고, 같은 장면을 더 가까이 그린다.
        if shot.part != nil { return first }
        // 사람이 있는 장면은 장소를 그대로 두고, 행동만 가장 그리기 쉬운 것으로 바꾼다.
        if shot.person != nil { return first }
        switch shot.action {
        // 먹는 모습을 고친 장면에 먹는 행동이 없으면 또 떨어진다.
        case .eat: return usable && fix.contains(#/(?i)\b(eat|eating|bite|chopsticks|spoon|fork|sip|drinking)\b/#) ? fix : first
        // 쓰는 모습을 고친 장면에 사람이 빠지면 "소파에서 꼬옥" 같은 설명과 어긋난다.
        case .use: return usable && (!ImageEngine.hasPerson(first) || fix.contains(#/(?i)\b(adult|person|hands?|palms?|arms?|shoulder|lap|wearing|worn)\b/#)) ? fix : first
        case nil: return usable ? fix : shot.solo ? first : CopyWriter.plainScene
        }
    }

    mutating func draw(_ i: Int, in group: inout Group, fix: String = "") async throws {
        // 글자가 있는 부분을 가까이 보여 주는 자리는 등록한 사진에서 그대로 잘라 쓴다. 검사할 것이 없다.
        if !printed.isEmpty, let cut = (shots[i].spot ?? shots[i].part)?.enlarged(from: photos, ratio: shots[i].ratio) {
            result.images[shots[i].key] = cut
            result.cropped += 1
            result.real.insert(shots[i].key)
            states[i] = .done
            return
        }
        // 글자가 있는데 깨끗하게 오린 것이 없으면 글자까지 새로 그리게 되고, 그러면 거의 다 떨어진다. 첫 장면만 그려 보고 나머지는 등록한 사진으로 채우거나 비운다.
        // 꺼내 담은 음식을 먹는 장면과 사람이 쓰는 영상은 포장의 글자가 중심이 아니므로 그대로 그린다.
        if i > 0, result.isUncut, shots[i].person == nil, shots[i].ending == nil, !(shots[i].action == .eat && look?.hasPlain == true) {
            if !useReal(i) { drop(i) }
            return
        }
        let scene = tries[i] == 1 ? jobs[i].scene : scene(i, fix: fix)
        if tries[i] > 1 {
            // 사람이 빠지거나 들어가면 그릴 크기도 달라진다.
            let item = jobs[i].item
            jobs[i] = job(i, scene)
            jobs[i].item = item
            jobs[i].person = pinned.contains(i) ? shots[i].person?.resting : shots[i].person?.simpler
            jobs[i].part = shots[i].part?.closer
        }
        if let printed = jobs[i].printed, let stage = printed.reference(), let cover = printed.cover() {
            let scene = !shots[i].solo && shots[i].person == nil && Illustrator.isTouched(scene) ? (Illustrator.isTouched(jobs[i].scene) ? CopyWriter.plainScene : jobs[i].scene) : scene
            // 치수를 적을 흰 배경 사진은 그릴 것이 없다.
            if shots[i].space.contains("pure white") {
                (used[i], drawing, states[i]) = (scene, drawing + 1, .queued)
                group.addTask { .drawn(i, printed.white()) }
                return
            }
            let prompt = ImageEngine.prompt(around: scene, dark: jobs[i].dark, person: jobs[i].person, empty: shots[i].isEmpty)
            let number = try await painter.add(stage: stage, cover: cover, prompt: prompt, hold: 1, quick: fast)
            used[i] = scene
            drawing += 1
            states[i] = tries[i] > 1 ? .redo : .queued
            group.addTask { [painter, fast] in
                if let made = try await painter.image(number).flatMap({ printed.relit(from: $0) }) { return .drawn(i, made) }
                // 상품의 모양이 달라져 글자를 맞출 수 없으면, 자리를 더 오래 붙들고 한 번 더 그린다.
                let again = try await painter.add(stage: stage, cover: cover, prompt: prompt, hold: 2, quick: fast)
                return .drawn(i, try await painter.image(again).flatMap { printed.relit(from: $0) ?? printed.restored(on: $0) })
            }
            return
        }
        let name = product?.trimmed ?? ""
        let prompt = tries[i] == 1 ? prompts[i]
            : ImageEngine.prompt(jobs[i], scene: scene, product: name.isEmpty || name.contains(#/[가-힣]/#) ? "the product in the reference image." : name)
        let number = try await painter.add(jobs[i], prompt: prompt)
        used[i] = tries[i] == 1 ? jobs[i].scene : scene
        drawing += 1
        states[i] = tries[i] > 1 ? .redo : .queued
        let spare = jobs[i].spare, person = shots[i].person != nil || shots[i].action != nil || !shots[i].solo && (ImageEngine.hasPerson(used[i]) || used[i].contains(#/(?i)\b(hands?|palms?|fingers?|fingertips?|arms?)\b/#))
        // 어두운 장면의 상품을 밝은 사진의 색에 맞추면 합성한 것처럼 떠 보인다.
        let dark = shots[i].dark
        group.addTask { [color, painter] in .drawn(i, try await Self.finished(number, spare: spare, color: dark ? nil : color, person: person, painter: painter)) }
    }
}
