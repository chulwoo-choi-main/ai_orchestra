import CoreGraphics
import Foundation

/// 사진을 동영상으로 만들어 장면에 넣는다.
extension ShortsRenderer.Reel {
    /// `joined`면 사진이 다음 사진으로 이어서 변하고, 아니면 사진마다 따로 움직인다.
    private typealias Plan = (scene: Int, joined: Bool)

    /// 판매자에게 알릴 말을 돌려준다. 동영상을 쓰지 못한 장면은 멈춘 사진으로 둔다.
    mutating func animate(_ step: @escaping @Sendable (String) -> Void) async throws -> [String] {
        let plans = moving.map { (scene: $0, joined: canJoin($0)) }
        let first = try await fill(plans, step: step)
        // 이어서 변하는 동영상이 어색하면 사진마다 따로 움직이게 한다.
        let again = plans.filter { $0.joined && first.failed.contains($0.scene) }.map { (scene: $0.scene, joined: false) }
        let second = try await fill(again, again: true, step: step)
        let failed = first.failed.filter { i in !again.contains { $0.scene == i } } + second.failed, missing = failed.count + first.partly + second.partly
        for i in failed { scenes[i] = builders[i].build() }
        var notes: [String] = []
        if !first.checked || !second.checked { notes.append("\(Motion.mark)상품이 실제와 같은지 AI가 검사하지 못했어요. 올리기 전에 꼭 확인해 주세요.") }
        if missing > 0 { notes.append("\(Motion.mark)\(moving.count)장면 중 \(missing)장면은 만들지 못했거나 상품이 달라 보여서, 전부나 일부를 멈춘 사진으로 넣었어요.") }
        return notes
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
        let lists = plan.joined ? (0..<photos.count - 1).map { [$0, $0 + 1] } : photos.indices.map { [$0] }
        // 사진이 여러 장이면 다음 사진과 겹치는 만큼 더 필요하다.
        let seconds = (scenes[i].duration + ShortsRenderer.transition) / Double(lists.count) + (plan.joined || lists.count == 1 ? 0 : Footage.blend)
        return lists.map { steps in
            let people = Motion.people(photos[steps[0]]).any
            let (text, holds) = copy.scenes[i].motionText(steps, filled: filled, people: people), ids = steps.compactMap { images[ShortsCopy.key(i, $0)]?.id.uuidString }
            return Motion.Clip(images: steps.map { photos[$0] }, text: text, key: "\(ids)\(footage.size)\(text)", people: people, holds: holds, seconds: seconds)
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
