import SwiftUI

/// 3. 필터를 고르거나 특징을 적고, 장수를 정해 만들기를 시작한다.
struct FilterSection: View {
    @ObservedObject var model: AppModel
    /// 만들기를 누른 뒤에 할 일.
    let started: () -> Void
    /// 사람이 나오는 이미지는 꼼꼼히 그려서 더 오래 걸린다.
    private var people: Bool { ShootFilter.hasPeople(model.filters) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeading(text: "3. 필터 고르기 또는 특징 적기", hint: model.filters.isEmpty ? "필터를 고르지 않으면 적은 특징을 살려서 만들어요" : "묶음마다 여러 개를 고르면 섞어서 만들어요. 모두 끄면 특징으로 만들 수 있어요")
                Spacer()
                if !model.filters.isEmpty { Button("모두 끄기") { model.filters = [] }.controlSize(.small) }
            }
            Grid(alignment: .topLeading, horizontalSpacing: 12, verticalSpacing: 12) {
                ForEach(ShootFilter.groups, id: \.name) { group in
                    GridRow {
                        Text(group.name).font(.callout).foregroundStyle(.secondary).padding(.top, 7).gridColumnAlignment(.leading).fixedSize()
                        VStack(alignment: .leading, spacing: 6) {
                            Flow(spacing: 8) { ForEach(group.filters, content: chip) }
                            if group.filters == ShootFilter.sexes, !people {
                                Text("고르지 않으면 사람 없이 만들어요. 연령대는 성별을 골라야 쓸 수 있어요.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
            if model.filters.isEmpty {
                InfoField(title: "살릴 특징 (한 줄에 하나씩)", hint: "예:\n상큼한 오렌지 맛\n가방에 쏙 들어가는 크기\n부드러운 면 소재", text: $model.info.features, lines: 4...8)
                Text("왼쪽 '특징'과 같은 칸이에요. 특징마다 어울리는 소품과 장소를 골라 사람 없이 만들어요.\(model.info.ownLines.count > model.shootCount ? " 특징이 장수보다 많아서 눈에 잘 보이는 것부터 만들어요." : "")").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 14) {
                Stepper("장수 \(model.shootCount)장", value: $model.shootCount, in: 1...Settings.shootMax).monospacedDigit().fixedSize()
                Text("\(max(1, (20 + model.shootCount * (people ? 65 : 45)) / 60))~\((80 + model.shootCount * (people ? 95 : 65)) / 60)분 걸려요").font(.callout).foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                if let blocker = model.shootBlocker { Text(blocker).font(.callout).foregroundStyle(.secondary) }
                Button("제품 이미지 만들기") {
                    model.makeShoot()
                    started()
                }
                .buttonStyle(.borderedProminent).controlSize(.large).disabled(model.shootBlocker != nil)
            }
            if ShootFilter.needed(model.filters) > model.shootCount {
                Text("고른 필터가 장수보다 많아서 일부는 빠져요. 모두 쓰려면 \(ShootFilter.needed(model.filters))장이 필요해요.\(ShootFilter.needed(model.filters) > Settings.shootMax ? " 한 번에 \(Settings.shootMax)장까지 만들 수 있으니 나눠서 만들어 주세요." : "")")
                    .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func chip(_ filter: ShootFilter) -> some View {
        let isOn = model.filters.contains(filter), isOff = filter.needsSex && !people
        return Button { model.filters.formSymmetricDifference([filter]) } label: {
            HStack(spacing: 4) {
                if isOn { Image(systemName: "checkmark").font(.caption.bold()) }
                Text(filter.rawValue)
            }
            .padding(.horizontal, 13).padding(.vertical, 6)
            .background(Capsule().fill(isOn ? Color.accentColor.opacity(0.2) : .clear))
            .overlay(Capsule().strokeBorder(isOn ? Color.accentColor : Color.secondary.opacity(0.45)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain).disabled(isOff).opacity(isOff ? 0.4 : 1).accessibilityAddTraits(isOn && !isOff ? .isSelected : [])
    }
}
