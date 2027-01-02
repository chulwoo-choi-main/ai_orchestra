import SwiftUI

/// 왼쪽: 사진과 상품 정보.
struct Sidebar: View {
    @ObservedObject var model: AppModel
    @State private var targeted = false
    @State private var comparing: Photo?
    @State private var clearing = false
    private var isEmpty: Bool { model.photos.isEmpty && model.info.allText.trimmed.isEmpty }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("상품 사진").font(.headline)
                    Spacer()
                    Text("\(model.photos.count)장").foregroundStyle(.secondary).monospacedDigit()
                    Button("모두 비우기") { clearing = true }.controlSize(.small).disabled(isEmpty || model.isBusy)
                        .help("다른 상품을 만들 때 사진과 상품 정보를 한 번에 비워요.")
                        .confirmationDialog("사진과 상품 정보를 모두 비울까요?", isPresented: $clearing) {
                            Button("모두 비우기", role: .destructive, action: model.clearDraft)
                            Button("취소", role: .cancel) {}
                        } message: { Text("만든 결과와 원본 사진 파일은 지우지 않아요.") }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                    ForEach(Array(model.photos.enumerated()), id: \.element.id) { index, photo in PhotoThumbnail(model: model, photo: photo, index: index) { comparing = photo } }
                    Button(action: model.pickPhotos) {
                        VStack(spacing: 4) {
                            Image(systemName: "plus").font(.title2)
                            Text("사진 추가").font(.callout)
                        }
                        .frame(maxWidth: .infinity, minHeight: 90)
                        .background(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.secondary.opacity(0.5), style: .init(lineWidth: 1, dash: [5])))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Text("사진을 끌어다 놓아 추가하거나 순서를 바꿀 수 있어요.").font(.caption).foregroundStyle(.secondary)

                if model.photos.count > 10 {
                    Text("올린 사진은 모두 결과물에 들어가요. 사진이 많을수록 만드는 시간이 늘고 숏폼과 상세페이지가 길어져요.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }

                CleanPanel(model: model)

                Text("상품 정보").font(.headline).padding(.top, 8)
                Text("적은 내용을 사실로 써요. 상세페이지에는 포장과 웹에서 확인한 사실도 들어가고, 출처는 결과 폴더의 \"상품 자료.txt\"에 적어요. 크기, 소재, 구성, 관리 방법까지 자세히 적을수록 페이지가 길고 알차져요.").font(.caption).foregroundStyle(.secondary)
                InfoField(title: "상품명", hint: "예: 데일리 머그컵", text: $model.info.name, lines: 1...1)
                InfoField(title: "특징 (한 줄에 하나씩)", hint: "예:\n크기 지름 8cm, 높이 9cm\n소재 세라믹\n용량 350ml\n구성 머그컵 1개\n관리 부드러운 수세미로 세척", text: $model.info.features, lines: 7...12)
                if HealthFood(model.info) != nil {
                    Text("건강기능식품은 포장에 적힌 기능성 내용, 1일 섭취량, 섭취 시 주의사항을 글자 그대로 적어 주세요. 병이 낫는다는 말이나 후기는 적어도 광고에 쓰지 않아요.").font(.caption).foregroundStyle(.secondary)
                }
                InfoField(title: "배송·교환 안내", hint: "적지 않으면 상세페이지에서 빠져요", text: $model.info.shipping, lines: 2...5)

                Label("AI로 만들 때 사진과 상품 정보, 참고영상에서 뽑은 장면 사진이 OpenAI(코덱스)와 Google(안티그래비티)로 전송돼요. 한도가 차면 Anthropic(클로드)으로도 전송돼요. 상품을 찾을 때는 상품명만 Google과 Anthropic으로 전송돼요.", systemImage: "info.circle")
                    .font(.caption).foregroundStyle(.secondary).padding(.top, 6)
            }
            .padding(20)
        }
        .sheet(item: $comparing) { CleanCompare(model: model, photo: $0) }
        .background(targeted ? Color.accentColor.opacity(0.12) : Color.clear)
        .dropDestination(for: URL.self) { urls, _ in model.add(urls); return true } isTargeted: { targeted = $0 }
    }
}

/// 상품 정보를 적는 칸.
private struct InfoField: View {
    let title: String, hint: String
    @Binding var text: String
    let lines: ClosedRange<Int>

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.callout)
            // 여러 줄 칸에서는 return 키로 줄을 바꿀 수 있어야 한다.
            if lines.upperBound == 1 {
                TextField(title, text: $text, prompt: Text(hint)).textFieldStyle(.roundedBorder).labelsHidden()
            } else {
                TextEditor(text: $text)
                    .font(.body).scrollContentBackground(.hidden).padding(.vertical, 6).padding(.horizontal, 2)
                    .frame(height: CGFloat(lines.lowerBound) * 18 + 14)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .textBackgroundColor)))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.secondary.opacity(0.3)))
                    .overlay(alignment: .topLeading) {
                        if text.isEmpty { Text(hint).foregroundStyle(.tertiary).padding(.leading, 7).padding(.top, 6).allowsHitTesting(false) }
                    }
                    .accessibilityLabel(title)
            }
        }
    }
}
