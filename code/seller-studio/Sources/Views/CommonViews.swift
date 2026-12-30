import SwiftUI

/// 제목이 붙은 글 칸.
struct EditField: View {
    let title: String
    @Binding var text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            TextField(title, text: $text, axis: .vertical).textFieldStyle(.roundedBorder).labelsHidden()
        }
    }
}

/// 올리기 전에 확인할 내용.
struct CheckList: View {
    let items: [String]
    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Label("올리기 전에 확인할 내용", systemImage: "checklist").font(.callout.bold())
                ForEach(Array(items.enumerated()), id: \.offset) { Text("• \($0.element)").font(.callout).fixedSize(horizontal: false, vertical: true) }
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.14)))
        }
    }
}

struct EnhanceToggle: View {
    @ObservedObject var model: AppModel
    var body: some View {
        Toggle("비교·연출 이미지", isOn: $model.enhance)
            .help("쿠팡, 스마트스토어 등의 비슷한 상품과 비교하고 설명에 맞는 이미지를 새로 만들어요. 비교를 포함해 상세페이지는 보통 4~6분, 동영상을 넣은 숏폼은 6~8분쯤 걸려요.")
    }
}

/// 정사각형 칸에 담은 그림. `fill`이 아니면 잘리는 곳 없이 모두 보여 준다.
struct Tile: View {
    let image: CGImage
    var fill = true
    var body: some View {
        Color.secondary.opacity(0.1).aspectRatio(1, contentMode: .fit)
            .overlay { Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: fill ? .fill : .fit) }
            .clipShape(RoundedRectangle(cornerRadius: 6)).contentShape(Rectangle())
    }
}

/// 단계 제목과 짧은 안내.
struct SectionHeading: View {
    let text: String
    var hint = ""
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(text).font(.title3.bold())
            Text(hint).font(.callout).foregroundStyle(.secondary)
        }
    }
}

func copyText(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
}

/// 한 줄에 다 들어가지 않으면 다음 줄로 넘긴다.
struct Flow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let places = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: places.map(\.maxX).max() ?? 0, height: places.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, place) in zip(subviews, arrange(subviews, width: bounds.width)) {
            view.place(at: CGPoint(x: bounds.minX + place.minX, y: bounds.minY + place.minY), proposal: ProposedViewSize(place.size))
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        var x: CGFloat = 0, y: CGFloat = 0, tall: CGFloat = 0
        return subviews.map { view in
            let size = view.sizeThatFits(.unspecified)
            // 소수점 차이로 줄이 바뀌지 않게 조금 여유를 둔다.
            if x > 0, x + size.width > width + 0.5 { (x, y, tall) = (0, y + tall + spacing, 0) }
            defer { x += size.width + spacing; tall = max(tall, size.height) }
            return CGRect(origin: CGPoint(x: x, y: y), size: size)
        }
    }
}
