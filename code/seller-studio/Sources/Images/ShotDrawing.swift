import CoreGraphics

/// 장면 하나를 모델에 맡기기.
extension ShotPainter {
    func job(_ i: Int, _ scene: String) -> ImageEngine.Job {
        let shot = shots[i], size = shot.pixels, chosen = look?.pick(scene, turn: i, solo: shot.solo), wanted = chosen?.scene ?? scene
        // 색 이름이 없으면 회색으로 바래고, "slate blue"처럼 자세히 적어도 바랜다. 큰 색 이름만 넣어 그리고 진한 정도는 나중에 맞춘다.
        let scene = color?.family.map { name in
            wanted.replacing(#/^The same ((light|dark|deep|pale|soft|bright|muted|matte|glossy|navy|green|blue|purple|gray|grey|mint|olive|teal|slate|denim|sky|steel|dusty)([- ](?=\w)))*/#) { _ in "The same \(name) " }
        } ?? wanted
        let spare = shot.action != .eat && ImageEngine.hasPerson(scene) ? size.1 / 7 / 16 * 16 : 0
        return ImageEngine.Job(scene: scene, space: shot.space, width: size.0, height: size.1 + spare, item: chosen?.item, spare: spare, part: shot.part, action: shot.action, dark: shot.dark)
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
        let shot = shots[i], first = jobs[i].scene, usable = !fix.isEmpty && !fix.contains(#/[가-힣]/#)
        // 가까이 찍은 장면은 전체 모습으로 바꾸지 않고, 같은 장면을 더 가까이 그린다.
        if shot.part != nil { return first }
        switch shot.action {
        // 먹는 모습을 고친 장면에 먹는 행동이 없으면 또 떨어진다.
        case .eat: return usable && fix.contains(#/(?i)\b(eat|eating|bite|chopsticks|spoon|fork|sip|drinking)\b/#) ? fix : first
        // 쓰는 모습을 고친 장면에 사람이 빠지면 "소파에서 꼬옥" 같은 설명과 어긋난다.
        case .use: return usable && (!ImageEngine.hasPerson(first) || fix.contains(#/(?i)\b(adult|person|hands?|palms?|arms?|shoulder|lap|wearing|worn)\b/#)) ? fix : first
        case nil: return usable ? fix : shot.solo ? first : CopyWriter.plainScene
        }
    }

    mutating func draw(_ i: Int, in group: inout Group, fix: String = "") async throws {
        let scene = scene(i, fix: fix)
        if tries[i] > 1 {
            // 사람이 빠지거나 들어가면 그릴 크기도 달라진다.
            let item = jobs[i].item
            jobs[i] = job(i, scene)
            jobs[i].item = item
            jobs[i].part = shots[i].part?.closer
        }
        let name = product?.trimmed ?? ""
        let prompt = tries[i] == 1 ? prompts[i]
            : ImageEngine.prompt(jobs[i], scene: scene, product: name.isEmpty || name.contains(#/[가-힣]/#) ? "the product in the reference image." : name)
        let number = try await painter.add(jobs[i], prompt: prompt)
        used[i] = tries[i] == 1 ? jobs[i].scene : scene
        drawing += 1
        states[i] = tries[i] > 1 ? .redo : .queued
        let spare = jobs[i].spare, person = shots[i].action != nil || ImageEngine.hasPerson(used[i]) || used[i].contains(#/(?i)\b(hands?|palms?|fingers?|fingertips?|arms?)\b/#)
        // 어두운 장면의 상품을 밝은 사진의 색에 맞추면 합성한 것처럼 떠 보인다.
        let dark = shots[i].dark
        group.addTask { [color, painter] in .drawn(i, try await Self.finished(number, spare: spare, color: dark ? nil : color, person: person, painter: painter)) }
    }
}
