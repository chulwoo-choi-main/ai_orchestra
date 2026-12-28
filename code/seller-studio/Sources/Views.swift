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
                }
                .pickerStyle(.segmented).labelsHidden().controlSize(.large).frame(width: 340)
                if tab == 0 { ShortsTab(model: model) } else { DetailTab(model: model) }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 1040, minHeight: 680)
        .alert("사진 추가 안내", isPresented: .init(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) {
            Button("확인") {}
        } message: { Text(model.notice ?? "") }
    }
}

// MARK: - 왼쪽: 사진과 상품 정보

struct Sidebar: View {
    @ObservedObject var model: AppModel
    @State private var targeted = false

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

                Text("상품 정보").font(.headline).padding(.top, 8)
                Text("적은 내용만 사실로 써요. 크기, 소재, 구성, 관리 방법까지 자세히 적을수록 페이지가 길고 알차져요.").font(.caption).foregroundStyle(.secondary)
                field("상품명", "예: 데일리 머그컵", $model.info.name, 1...1)
                field("특징 (한 줄에 하나씩)", "예:\n크기 지름 8cm, 높이 9cm\n소재 세라믹\n용량 350ml\n구성 머그컵 1개\n관리 부드러운 수세미로 세척", $model.info.features, 7...12)
                field("배송·교환 안내", "적지 않으면 상세페이지에서 빠져요", $model.info.shipping, 2...5)

                Label("AI로 만들 때 사진과 상품 정보가 OpenAI(코덱스)와 Google(안티그래비티)로 전송돼요. 한도가 차면 Anthropic(클로드)으로도 전송돼요.", systemImage: "info.circle")
                    .font(.caption).foregroundStyle(.secondary).padding(.top, 6)
            }
            .padding(20)
        }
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
            .overlay { Image(decorative: photo.image, scale: 1).resizable().scaledToFill() }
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
            .contentShape(Rectangle())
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
                Divider()
                Button("삭제", role: .destructive) { model.remove(photo) }
            }
    }
}

// MARK: - 공통

/// "4분 5초"처럼 읽기 쉽게 쓴 시간.
func clock(_ seconds: TimeInterval) -> String {
    let s = max(0, Int(seconds))
    return s < 60 ? "\(s)초" : "\(s / 60)분 \(s % 60)초"
}

struct TookText: View {
    let seconds: TimeInterval?
    var body: some View {
        if let seconds { Label("만드는 데 \(clock(max(1, seconds))) 걸렸어요", systemImage: "clock").font(.caption).foregroundStyle(.secondary) }
    }
}

struct StatusArea<Result: View>: View {
    let phase: Phase
    let start: Date
    let hasPhotos: Bool
    let guide: String
    let retry: () -> Void
    let basic: () -> Void
    let cancel: () -> Void
    @ViewBuilder let result: () -> Result

    var body: some View {
        switch phase {
        case .done: result()
        case .idle: center { Text(hasPhotos ? guide : "왼쪽에 상품 사진을 먼저 추가해 주세요.").foregroundStyle(.secondary) }
        case .working(let text, let value):
            center {
                if let value { ProgressView(value: value).frame(width: 260) } else { ProgressView() }
                Text(value.map { "\(text) (\(Int($0 * 100))%)" } ?? text).monospacedDigit().multilineTextAlignment(.center)
                TimelineView(.periodic(from: start, by: 1)) { now in
                    Label("걸린 시간 \(clock(now.date.timeIntervalSince(start)))", systemImage: "clock").monospacedDigit().foregroundStyle(.secondary)
                }
                Button("취소", action: cancel)
            }
        case .failed(let reason, let canLogin):
            center {
                Image(systemName: "exclamationmark.triangle").font(.largeTitle).foregroundStyle(.orange)
                Text(reason).multilineTextAlignment(.center).frame(maxWidth: 440).textSelection(.enabled)
                HStack {
                    if canLogin { Button("클로드 로그인", action: Assistant.openLogin).buttonStyle(.borderedProminent) }
                    Button("다시 시도", action: retry)
                    Button("AI 없이 만들기", action: basic)
                }
                .disabled(!hasPhotos)
            }
        }
    }

    private func center<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(spacing: 14, content: content).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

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
            .help("쿠팡, 스마트스토어 등의 비슷한 상품과 비교하고 설명에 맞는 이미지를 새로 만들어요. 비교를 포함해 보통 5~10분 걸려요.")
    }
}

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

// MARK: - 숏폼 탭

struct ShortsTab: View {
    @ObservedObject var model: AppModel
    @State private var copied: String?

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 20) {
                EnhanceToggle(model: model)
                Toggle("음성 안내", isOn: $model.voice)
                Toggle("배경음악", isOn: $model.music)
                Spacer()
                Button { model.makeShorts(.ai) } label: { Text("숏폼 생성").padding(.horizontal, 10) }
                    .buttonStyle(.borderedProminent).controlSize(.large).disabled(model.photos.isEmpty)
            }
            .disabled(model.isWorking)
            Divider()
            StatusArea(phase: model.shortsPhase, start: model.shortsStart, hasPhotos: !model.photos.isEmpty,
                       guide: "[숏폼 생성]을 누르면 유튜브 쇼츠와 인스타그램 릴스에 올릴 영상을 만들어요.",
                       retry: { model.makeShorts(.ai) }, basic: { model.makeShorts(.basic) }, cancel: model.cancelShorts) { result }
        }
    }

    @ViewBuilder private var result: some View {
        if let folder = model.shortsFolder, let copy = Binding($model.shortsCopy) {
            HStack(alignment: .top, spacing: 20) {
                VideoView(url: Output.file("mp4", in: folder))
                    .aspectRatio(9 / 16, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 12) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            CheckList(items: copy.wrappedValue.checkItems)
                            PrepPanel(model: model, staged: model.shortsShots)
                            HStack {
                                Button(copied == "y" ? "복사했어요" : "유튜브 문구 복사") { copyText(copy.wrappedValue.youtubeText + model.shortsNotice); copied = "y" }
                                Button(copied == "i" ? "복사했어요" : "인스타그램 문구 복사") { copyText(copy.wrappedValue.instagramText + model.shortsNotice); copied = "i" }
                            }
                            Text("장면별 문구").font(.headline)
                            Text("[숏폼 생성]을 다시 누르면 디자인과 이미지까지 새로 만들어요. *별표*로 감싼 말은 강조돼요.").font(.caption).foregroundStyle(.secondary)
                            ForEach(copy.scenes.indices, id: \.self) { i in
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("장면 \(i + 1)").font(.callout.bold())
                                    EditField(title: "작은 말", text: copy.scenes[i].label)
                                    EditField(title: "자막", text: copy.scenes[i].caption)
                                    EditField(title: "작은 설명", text: copy.scenes[i].sub)
                                    EditField(title: "음성", text: copy.scenes[i].narration)
                                }
                            }
                        }
                        .padding(.trailing, 12)
                    }
                    TookText(seconds: model.shortsTook)
                    HStack {
                        Button("고친 문구로 다시 만들기") { model.makeShorts(.edited) }.disabled(model.photos.isEmpty || model.isWorking)
                        Button("폴더 열기") { NSWorkspace.shared.activateFileViewerSelecting([Output.file("mp4", in: folder)]) }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .frame(maxHeight: .infinity)
        }
    }
}

struct VideoView: NSViewRepresentable {
    let url: URL
    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .inline
        return view
    }
    func updateNSView(_ view: AVPlayerView, context: Context) {
        if (view.player?.currentItem?.asset as? AVURLAsset)?.url != url { view.player?.pause(); view.player = AVPlayer(url: url) }
    }
    static func dismantleNSView(_ view: AVPlayerView, coordinator: ()) { view.player?.pause() }
}

// MARK: - 상세페이지 탭

struct DetailTab: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 20) {
                EnhanceToggle(model: model)
                Picker("가로 폭", selection: $model.pageWidth) {
                    Text("스마트스토어 (860px)").tag(860)
                    Text("쿠팡 (780px)").tag(780)
                }
                .pickerStyle(.radioGroup).horizontalRadioGroupLayout()
                Spacer()
                Button { model.makeDetail(.ai) } label: { Text("상세페이지 만들기").padding(.horizontal, 10) }
                    .buttonStyle(.borderedProminent).controlSize(.large).disabled(model.photos.isEmpty)
            }
            .disabled(model.isWorking)
            Divider()
            StatusArea(phase: model.detailPhase, start: model.detailStart, hasPhotos: !model.photos.isEmpty,
                       guide: "[상세페이지 만들기]를 누르면 쇼핑몰에 올릴 상세페이지를 만들어요.",
                       retry: { model.makeDetail(.ai) }, basic: { model.makeDetail(.basic) }, cancel: model.cancelDetail) { result }
        }
    }

    @ViewBuilder private var result: some View {
        if let folder = model.detailFolder, let copy = Binding($model.detailCopy) {
            HStack(alignment: .top, spacing: 20) {
                PageView(url: Output.file("jpg", in: folder))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.secondary.opacity(0.25)))
                VStack(alignment: .leading, spacing: 12) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            CheckList(items: copy.wrappedValue.checkItems)
                            PrepPanel(model: model, staged: model.detailShots)
                            Text("문구").font(.headline)
                            Text("[상세페이지 만들기]를 다시 누르면 디자인과 이미지까지 새로 만들어요.").font(.caption).foregroundStyle(.secondary)
                            EditField(title: "제목", text: copy.headline)
                            EditField(title: "설명", text: copy.subheadline)
                            ForEach(copy.sections.indices, id: \.self) { i in
                                Text("구역 \(i + 1)").font(.callout.bold())
                                EditField(title: "작은 말", text: copy.sections[i].label)
                                EditField(title: "제목", text: copy.sections[i].title)
                                EditField(title: "내용", text: copy.sections[i].body)
                                ForEach(copy.sections[i].items.indices, id: \.self) { n in EditField(title: "항목 \(n + 1)", text: copy.sections[i].items[n]) }
                            }
                            ForEach(copy.faqs.indices, id: \.self) { i in
                                EditField(title: "질문 \(i + 1)", text: copy.faqs[i].question)
                                EditField(title: "답 \(i + 1)", text: copy.faqs[i].answer)
                            }
                            ForEach(copy.specs.indices, id: \.self) { i in
                                EditField(title: "상품 정보: \(copy.wrappedValue.specs[i].label)", text: copy.specs[i].value)
                            }
                            Text("칸을 비우면 그 내용은 빠져요. *별표*로 감싼 말은 강조색으로 보여요.").font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(.trailing, 12)
                    }
                    Text("쇼핑몰에는 '나눠 올리기' 폴더의 이미지를 번호 순서대로 올리세요.").font(.caption).foregroundStyle(.secondary)
                    TookText(seconds: model.detailTook)
                    HStack {
                        Button("고친 문구로 다시 만들기") { model.makeDetail(.edited) }.disabled(model.photos.isEmpty || model.isWorking)
                        Button("폴더 열기") { NSWorkspace.shared.activateFileViewerSelecting([Output.file("jpg", in: folder)]) }
                    }
                }
                .frame(width: 320)
            }
            .frame(maxHeight: .infinity)
        }
    }
}

/// 저장된 이미지를 그대로 보여 준다. 미리보기와 결과물이 다를 일이 없다.
struct PageView: View {
    let url: URL
    var body: some View {
        GeometryReader { geo in
            if let image = NSImage(contentsOf: url) {
                ScrollView {
                    Image(nsImage: image).resizable().interpolation(.high)
                        .frame(width: geo.size.width, height: geo.size.width * image.size.height / image.size.width)
                        .accessibilityLabel("상세페이지 미리보기")
                }
                .id(url)
            }
        }
    }
}
