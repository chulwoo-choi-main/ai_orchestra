import AVKit
import SwiftUI
import WebKit

struct ContentView: View {
    @ObservedObject var model: AppModel
    @State private var tab = 0

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(model: model).frame(width: 330)
            Divider()
            VStack(spacing: 16) {
                Picker("작업", selection: $tab) {
                    Text("숏폼 만들기").tag(0)
                    Text("상세페이지 만들기").tag(1)
                    Text("제품 이미지 만들기").tag(2)
                }
                .pickerStyle(.segmented).labelsHidden().controlSize(.large).frame(width: 510)
                switch tab {
                case 0: ShortsTab(model: model)
                case 1: DetailTab(model: model)
                default: ProductImageTab(model: model, finder: model.finder)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 1040, minHeight: 680)
        .alert("파일 추가 안내", isPresented: .init(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) {
            Button("확인") {}
        } message: { Text(model.notice ?? "") }
    }
}

// MARK: - 왼쪽: 사진과 상품 정보

struct Sidebar: View {
    @ObservedObject var model: AppModel
    @State private var targeted = false
    @State private var comparing: Photo?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("상품 사진").font(.headline)
                    Spacer()
                    Text("\(model.photos.count) / \(Photo.maxCount)").foregroundStyle(.secondary).monospacedDigit()
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                    ForEach(Array(model.photos.enumerated()), id: \.element.id) { index, photo in thumbnail(photo, index) }
                    if model.photos.count < Photo.maxCount {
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
                }
                Text("사진을 끌어다 놓아 추가하거나 순서를 바꿀 수 있어요.").font(.caption).foregroundStyle(.secondary)

                CleanPanel(model: model)

                Text("상품 정보").font(.headline).padding(.top, 8)
                Text("적은 내용만 사실로 써요. 크기, 소재, 구성, 관리 방법까지 자세히 적을수록 페이지가 길고 알차져요.").font(.caption).foregroundStyle(.secondary)
                field("상품명", "예: 데일리 머그컵", $model.info.name, 1...1)
                field("특징 (한 줄에 하나씩)", "예:\n크기 지름 8cm, 높이 9cm\n소재 세라믹\n용량 350ml\n구성 머그컵 1개\n관리 부드러운 수세미로 세척", $model.info.features, 7...12)
                field("배송·교환 안내", "적지 않으면 상세페이지에서 빠져요", $model.info.shipping, 2...5)

                Label("AI로 만들 때 사진과 상품 정보, 참고영상에서 뽑은 장면 사진이 OpenAI(코덱스)와 Google(안티그래비티)로 전송돼요. 한도가 차면 Anthropic(클로드)으로도 전송돼요. 상품을 찾을 때는 상품명만 Google과 Anthropic으로 전송돼요.", systemImage: "info.circle")
                    .font(.caption).foregroundStyle(.secondary).padding(.top, 6)
            }
            .padding(20)
        }
        .sheet(item: $comparing) { CleanCompare(model: model, photo: $0) }
        .background(targeted ? Color.accentColor.opacity(0.12) : Color.clear)
        .dropDestination(for: URL.self) { urls, _ in model.add(urls); return true } isTargeted: { targeted = $0 }
    }

    private func field(_ title: String, _ hint: String, _ text: Binding<String>, _ lines: ClosedRange<Int>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.callout)
            // 여러 줄 칸에서는 return 키로 줄을 바꿀 수 있어야 한다.
            if lines.upperBound == 1 {
                TextField(title, text: text, prompt: Text(hint)).textFieldStyle(.roundedBorder).labelsHidden()
            } else {
                TextEditor(text: text)
                    .font(.body).scrollContentBackground(.hidden).padding(.vertical, 6).padding(.horizontal, 2)
                    .frame(height: CGFloat(lines.lowerBound) * 18 + 14)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .textBackgroundColor)))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.secondary.opacity(0.3)))
                    .overlay(alignment: .topLeading) {
                        if text.wrappedValue.isEmpty { Text(hint).foregroundStyle(.tertiary).padding(.leading, 7).padding(.top, 6).allowsHitTesting(false) }
                    }
                    .accessibilityLabel(title)
            }
        }
    }

    private func thumbnail(_ photo: Photo, _ index: Int) -> some View {
        Color.clear.frame(height: 90)
            .overlay { Image(decorative: model.picture(photo), scale: 1).resizable().scaledToFill() }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.secondary.opacity(0.25)))
            .overlay(alignment: .bottomLeading) {
                if index == 0 {
                    Text("대표").font(.caption.bold()).foregroundStyle(.white).padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(Color.black.opacity(0.75))).padding(5)
                }
            }
            .overlay(alignment: .topTrailing) {
                Button { model.remove(photo) } label: {
                    Image(systemName: "xmark.circle.fill").font(.title3).symbolRenderingMode(.palette).foregroundStyle(.white, .black.opacity(0.7))
                }
                .buttonStyle(.plain).padding(4).accessibilityLabel("사진 \(index + 1) 삭제").help("삭제")
            }
            .overlay(alignment: .bottomTrailing) {
                if model.tidy, model.cleaned[photo.digest]?.image != nil, !model.keepOriginal.contains(photo.digest) {
                    Text("지움").font(.caption.bold()).foregroundStyle(.white).padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(Color.accentColor)).padding(5)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { if model.cleaned[photo.digest] != nil { comparing = photo } }
            .draggable(photo.id.uuidString)
            .dropDestination(for: String.self) { items, _ in
                guard let id = items.first.flatMap(UUID.init) else { return false }
                model.move(id, to: index)
                return true
            }
            .contextMenu {
                Button("대표 사진으로 쓰기") { model.move(photo.id, to: 0) }.disabled(index == 0)
                Button("앞으로 옮기기") { model.move(photo.id, to: index - 1) }.disabled(index == 0)
                Button("뒤로 옮기기") { model.move(photo.id, to: index + 1) }.disabled(index == model.photos.count - 1)
                Button("원본과 비교") { comparing = photo }.disabled(model.cleaned[photo.digest] == nil)
                Divider()
                Button("삭제", role: .destructive) { model.remove(photo) }
            }
    }
}
