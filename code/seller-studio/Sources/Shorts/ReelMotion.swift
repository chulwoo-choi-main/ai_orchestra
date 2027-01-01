import CoreGraphics
import Foundation

/// 사진을 동영상으로 만들어 장면에 넣는다.
extension ShortsRenderer.Reel {
    /// `acts`면 사람이 동작의 처음부터 끝까지 움직이고(`free`면 끝 모습은 정해 주지 않고), `joined`면 사진이 다음 사진으로 이어서 변하고, 아니면 사진마다 따로 움직인다.
    private typealias Plan = (scene: Int, joined: Bool, acts: Bool, free: Bool)

    /// 판매자에게 알릴 말을 돌려준다. 동영상을 쓰지 못한 장면은 멈춘 사진으로 둔다.
    mutating func animate(_ step: @escaping @Sendable (String) -> Void) async throws -> [String] {
        let plans = moving.map { (scene: $0, joined: canJoin($0), acts: hasAct($0), free: hasAct($0) && jumps($0)) }
        var first = try await fill(plans, step: step)
        // 쓰는 동작이 어색하면 처음 모습에서만 움직이게 한 번 더 만든다. 마친 모습의 얼굴이 조금 다르면 그쪽으로 가면서 다른 사람처럼 바뀐다.
        // 상품을 사진 그대로 얹는 장면은 끝을 정해 주지 않으면 상품 쪽으로 손을 뻗으므로 마친 모습을 그대로 쓴다.
        let retry = plans.filter { $0.acts && !$0.free && first.failed.contains($0.scene) }.map { (scene: $0.scene, joined: false, acts: true, free: scenes[$0.scene].footage?.products[0] == nil) }, more = try await fill(retry, again: true, step: step)
        first.failed.removeAll { i in retry.contains { $0.scene == i } && !more.failed.contains(i) }
        first.checked = first.checked && more.checked
        // 그래도 어색하면 사람이 가만히 숨 쉬는 모습으로 바꾸고, 이어서 변하는 동영상이 어색하면 사진마다 따로 움직이게 한다.
        let again = plans.filter { ($0.joined || $0.acts) && first.failed.contains($0.scene) }.map { (scene: $0.scene, joined: false, acts: false, free: false) }
        let second = try await fill(again, again: true, step: step)
        let failed = first.failed.filter { i in !again.contains { $0.scene == i } } + second.failed, missing = failed.count + first.partly + second.partly
        for i in failed { scenes[i] = builders[i].build() }
        var notes: [String] = []
        if !first.checked || !second.checked { notes.append("\(Motion.mark)상품이 실제와 같은지 AI가 검사하지 못했어요. 올리기 전에 꼭 확인해 주세요.") }
        let acts = plans.filter(\.acts), still = acts.filter { first.failed.contains($0.scene) && !second.failed.contains($0.scene) }.count
        if still > 0 { notes.append("\(Motion.mark)사람이 쓰는 동작 \(acts.count)장면 중 \(still)장면은 손이나 상품이 어색해서, 사람이 가만히 있는 모습으로 바꿨어요.") }
        if missing > 0 { notes.append("\(Motion.mark)\(moving.count)장면 중 \(missing)장면은 만들지 못했거나 상품이나 사람이 어색해 보여서, 전부나 일부를 멈춘 사진으로 넣었어요.") }
        return notes
    }

    /// 사람이 동작을 마친 모습까지 있는 장면인지.
    private func hasAct(_ i: Int) -> Bool { scenes[i].footage.map { $0.photos.count == 1 && $0.ending != nil } ?? false }

    /// 마친 모습의 사람이 처음보다 훨씬 크거나 작게, 또는 멀리 떨어져 그려졌는지. 그 사이를 이으면 얼굴이 겹치고 뭉개진다.
    private func jumps(_ i: Int) -> Bool {
        guard let footage = scenes[i].footage, footage.products[0] == nil, let ending = footage.ending,
              let a = footage.keep.heads.max(by: { $0.height < $1.height }), let b = KeepArea(ending).heads.max(by: { $0.height < $1.height }) else { return false }
        return !(0.8...1.25).contains(b.height / a.height) || abs(b.midX - a.midX) > a.width * 0.6
    }

    /// 사진이 여러 장이고 이웃한 사진끼리 모두 닮았는지.
    private func canJoin(_ i: Int) -> Bool {
        guard let photos = scenes[i].footage?.photos, photos.count > 1 else { return false }
        return zip(photos, photos.dropFirst()).allSatisfy(Motion.alike)
    }

    /// 장면 하나에 필요한 동영상. 이어서 변하게 하면 사진 사이마다, 아니면 사진마다 하나다.
    private func clips(_ plan: Plan) -> [Motion.Clip] {
        let i = plan.scene
        guard let footage = scenes[i].footage else { return [] }
        let photos = footage.photos, filled = (copy.scenes[i].photos ?? []).isEmpty && images[ShortsCopy.key(i, 0)]?.staged == false
        if plan.acts, let ending = footage.ending {
            let text = copy.scenes[i].actionText(copy.person), id = images[ShortsCopy.key(i, 0)]?.id.uuidString ?? ""
            return [Motion.Clip(images: plan.free ? [photos[0]] : [photos[0], ending], text: text, key: "\(id)\(footage.size)\(plan.free)\(text)", people: true, acts: true, seconds: scenes[i].duration + ShortsRenderer.transition, product: footage.products[0])]
        }
        let lists = plan.joined ? (0..<photos.count - 1).map { [$0, $0 + 1] } : photos.indices.map { [$0] }
        // 사진이 여러 장이면 다음 사진과 겹치는 만큼 더 필요하다.
        let seconds = (scenes[i].duration + ShortsRenderer.transition) / Double(lists.count) + (plan.joined || lists.count == 1 ? 0 : Footage.blend)
        return lists.map { steps in
            let people = Motion.people(photos[steps[0]]).any, product = steps.count == 1 ? footage.products[steps[0]] : nil
            let (text, holds) = copy.scenes[i].motionText(steps, filled: filled, people: people, kept: product != nil), ids = steps.compactMap { images[ShortsCopy.key(i, $0)]?.id.uuidString }
            return Motion.Clip(images: steps.map { photos[$0] }, text: text, key: "\(ids)\(footage.size)\(text)", people: people, holds: holds, seconds: seconds, product: product)
        }
    }

    /// 동영상을 만들어 장면에 넣는다. `failed`는 하나도 넣지 못한 장면, `partly`는 일부만 넣은 장면의 수다.
    private mutating func fill(_ plans: [Plan], again: Bool = false, step: @escaping @Sendable (String) -> Void) async throws -> (failed: [Int], partly: Int, checked: Bool) {
        let lists = plans.map(clips), all = Array(lists.joined()), product = copy.productEnglish ?? copy.productName
        guard !all.isEmpty else { return ([], 0, true) }
        let made = try await WorkLog.step("장면 \(plans.count)개 \(again ? "다시 " : "")동영상으로 만들기") { try await Motion.make(all, product: product, step: step) }
        var rest = made.clips[...], failed: [Int] = [], partly = 0
        for (plan, list) in zip(plans, lists) {
            let own = Array(rest.prefix(list.count)), done = own.compactMap { $0 }.count
            rest = rest.dropFirst(list.count)
            // 사진마다 따로 움직이는 장면은 만들지 못한 사진만 멈춰 둔다.
            if done == 0 || plan.joined && done < list.count { failed.append(plan.scene); continue }
            if done < list.count { partly += 1 }
            scenes[plan.scene].footage?.clips = own.map { $0 ?? [] }
            scenes[plan.scene].footage?.lengths = list.map(\.length)
            scenes[plan.scene].footage?.joined = plan.joined
            scenes[plan.scene].footage?.calm = !plan.joined && list.allSatisfy(\.holds)
        }
        return (failed, partly, made.checked)
    }
}
