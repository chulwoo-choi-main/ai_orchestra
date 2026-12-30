import SwiftUI

/// 연출 이미지와 비슷한 상품 비교. 두 탭이 함께 쓴다.
struct PrepPanel: View {
    @ObservedObject var model: AppModel
    var staged: [Asset]

    var body: some View {
        Group {
            if !staged.isEmpty { StagedGrid(model: model, staged: staged) }
            if let market = model.prep?.market { MarketPanel(model: model, market: market) }
        }
    }
}

/// 새로 만든 이미지. 눌러서 결과물에서 뺀다.
private struct StagedGrid: View {
    @ObservedObject var model: AppModel
    let staged: [Asset]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("연출 이미지").font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 64, maximum: 84), spacing: 8)], alignment: .leading, spacing: 8) {
                ForEach(Array(staged.enumerated()), id: \.element.id) { i, asset in
                    let off = model.excluded.contains(asset.id)
                    Button { if off { model.excluded.remove(asset.id) } else { model.excluded.insert(asset.id) } } label: {
                        Image(decorative: asset.image, scale: 1).resizable().scaledToFill()
                            .frame(width: 64, height: 100).clipShape(RoundedRectangle(cornerRadius: 6)).opacity(off ? 0.25 : 1)
                            .overlay(alignment: .topTrailing) {
                                Image(systemName: off ? "circle" : "checkmark.circle.fill").symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, Color.accentColor).padding(4)
                            }
                    }
                    .buttonStyle(.plain).accessibilityLabel("연출 이미지 \(i + 1) \(off ? "넣기" : "빼기")")
                }
            }
            Text("마음에 들지 않는 이미지를 눌러 빼고 [고친 문구로 다시 만들기]를 누르세요.").font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// 비슷한 상품과 유튜브 영상 비교.
private struct MarketPanel: View {
    @ObservedObject var model: AppModel
    let market: MarketReport

    var body: some View {
        DisclosureGroup("비슷한 상품 비교") {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(market.products.enumerated()), id: \.offset) { _, product in item(product.name, product.url, "\(product.market) · \(product.price)", product.appeal) }
                Text("가격대: \(market.priceRange)").font(.callout)
                Text("구매자가 궁금해하는 점").font(.callout.bold())
                ForEach(Array(market.buyerQuestions.enumerated()), id: \.offset) { Text("• \($0.element)").font(.callout) }
                if let videos = market.videos, !videos.isEmpty {
                    Text("유튜브의 비슷한 상품 영상").font(.callout.bold())
                    ForEach(Array(videos.enumerated()), id: \.offset) { _, video in item(video.title, video.url, "\(video.channel) · 조회수 \(video.views)", video.hook) }
                    Text("영상은 AI가 직접 본 것이 아니라 제목과 설명으로 확인했어요.").font(.caption).foregroundStyle(.secondary)
                }
                Button("다음에 새로 비교하기") { model.resetPrep() }.controlSize(.small).disabled(model.isWorking)
                Text("AI가 웹에서 찾은 내용이라 실제와 다를 수 있어요. 링크에서 확인해 주세요.").font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
        }
        .font(.headline)
    }

    private func item(_ name: String, _ address: String, _ note: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let url = URL(string: address), url.scheme == "https" { Link(name, destination: url) } else { Text(name) }
            Text(note).font(.caption).foregroundStyle(.secondary)
            Text(text).font(.callout)
        }
    }
}
