import SwiftUI

/// 연출 이미지와 비슷한 상품 비교. 두 탭이 함께 쓴다.
struct PrepPanel: View {
    @ObservedObject var model: AppModel
    var staged: [Asset]

    var body: some View {
        Group {
            if !staged.isEmpty {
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
            if let market = model.prep?.market {
                DisclosureGroup("비슷한 상품 비교") {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(Array(market.products.enumerated()), id: \.offset) { _, product in
                            VStack(alignment: .leading, spacing: 2) {
                                if let url = URL(string: product.url), url.scheme == "https" { Link(product.name, destination: url) } else { Text(product.name) }
                                Text("\(product.market) · \(product.price)").font(.caption).foregroundStyle(.secondary)
                                Text(product.appeal).font(.callout)
                            }
                        }
                        Text("가격대: \(market.priceRange)").font(.callout)
                        Text("구매자가 궁금해하는 점").font(.callout.bold())
                        ForEach(Array(market.buyerQuestions.enumerated()), id: \.offset) { Text("• \($0.element)").font(.callout) }
                        if let videos = market.videos, !videos.isEmpty {
                            Text("유튜브의 비슷한 상품 영상").font(.callout.bold())
                            ForEach(Array(videos.enumerated()), id: \.offset) { _, video in
                                VStack(alignment: .leading, spacing: 2) {
                                    if let url = URL(string: video.url), url.scheme == "https" { Link(video.title, destination: url) } else { Text(video.title) }
                                    Text("\(video.channel) · 조회수 \(video.views)").font(.caption).foregroundStyle(.secondary)
                                    Text(video.hook).font(.callout)
                                }
                            }
                            Text("영상은 AI가 직접 본 것이 아니라 제목과 설명으로 확인했어요.").font(.caption).foregroundStyle(.secondary)
                        }
                        Button("다음에 새로 비교하기") { model.resetPrep() }.controlSize(.small).disabled(model.isWorking)
                        Text("AI가 웹에서 찾은 내용이라 실제와 다를 수 있어요. 링크에서 확인해 주세요.").font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                }
                .font(.headline)
            }
        }
    }
}

func copyText(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
}

/// 숏폼을 왜 이렇게 구성했는지.
struct StrategyPanel: View {
    let lines: [String]
    var body: some View {
        if !lines.isEmpty {
            DisclosureGroup("이렇게 구성했어요") {
                VStack(alignment: .leading, spacing: 6) { ForEach(lines, id: \.self) { Text($0).font(.callout) } }
                    .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            }
            .font(.headline)
        }
    }
}
