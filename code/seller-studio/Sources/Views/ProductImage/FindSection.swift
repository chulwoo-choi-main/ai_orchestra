import SwiftUI

/// 1. 판매 중인 상품을 찾아 이미지를 받는다.
struct FindSection: View {
    @ObservedObject var model: AppModel
    @ObservedObject var finder: ProductFinder
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(text: "1. 판매 중인 상품 찾기", hint: "사진이 이미 있으면 건너뛰어도 돼요")
            HStack {
                TextField("상품명", text: $model.info.name, prompt: Text("예: 라탄 무드등")).textFieldStyle(.roundedBorder).labelsHidden().onSubmit(find)
                Button("상품 찾기", action: find).disabled(model.info.name.trimmed.isEmpty || finder.isWorking)
            }
            search
            switch finder.state {
            case .idle: EmptyView()
            case .working(let text): WorkingRow(text: text, start: finder.start, cancel: finder.cancel)
            case .failed(let reason): Label(reason, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            case .done: found
            }
        }
    }

    /// 자동으로 가져올 수 없는 곳은 브라우저로 열어 직접 고르게 한다.
    @ViewBuilder private var search: some View {
        let pages = ProductSearch.pages(model.info.name)
        if !pages.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("직접 찾아보기").font(.callout.bold())
                Flow(spacing: 8) {
                    ForEach(pages, id: \.name) { page in
                        Button(page.name) { openURL(page.url) }.help("브라우저에서 '\(model.info.name.trimmed)' 검색 결과를 열어요")
                    }
                }
                Text("브라우저가 열려요. 마음에 드는 이미지를 크게 연 뒤 오른쪽 클릭 → [이미지 복사]를 고르고, 돌아와서 아래 [붙여넣기]를 누르세요. 쓸 권리가 있는 사진만 써 주세요.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func find() { finder.find(model.info.name) }

    @ViewBuilder private var found: some View {
        let result = finder.result
        if !result.products.isEmpty {
            Text("'\(finder.word)' 상품 \(result.products.count)개를 찾았어요. 누르면 상품 페이지의 이미지를 볼 수 있어요.").font(.callout).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170, maximum: 240), spacing: 12)], alignment: .leading, spacing: 12) {
                ForEach(result.products) { product in
                    ProductCard(product: product, isChosen: finder.chosen?.id == product.id) { finder.choose(product) }
                }
            }
        }
        if let chosen = finder.chosen { gallery(chosen) }
        if !result.linkOnly.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("링크만 볼 수 있는 상품").font(.callout.bold())
                Text("쇼핑몰이 이미지를 가져가지 못하게 막은 곳이에요. 링크를 열어 이미지를 복사한 뒤 [붙여넣기]를 눌러 주세요.").font(.caption).foregroundStyle(.secondary)
                ForEach(result.linkOnly) { product in
                    HStack {
                        Text(product.name).lineLimit(1)
                        Text(product.market).foregroundStyle(.secondary).lineLimit(1)
                        Spacer()
                        Link("링크 열기", destination: product.url)
                    }
                    .font(.callout)
                }
            }
        }
    }

    private var isFull: Bool { model.photos.count >= Photo.maxCount }

    /// 누르면 제품 사진으로 올리고, 다시 누르면 뺀다.
    private func addButton(_ image: ShopImage) -> some View {
        let isAdded = model.isAdded(image)
        return Button(isAdded ? "올렸어요" : "바로 올리기", systemImage: isAdded ? "checkmark" : "plus") {
            if isAdded { model.remove(image) } else { model.add([image]) }
        }
        .controlSize(.small).tint(isAdded ? .green : nil).disabled(!isAdded && isFull)
        .help(isAdded ? "다시 누르면 제품 사진에서 빼요" : isFull ? "사진은 \(Photo.maxCount)장까지 올릴 수 있어요" : "내려받지 않고 아래 '제품 사진'에 바로 올려요")
    }

    private func gallery(_ product: FoundProduct) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if finder.isLoading {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text("상품 페이지의 이미지를 가져오고 있어요") }
            } else {
                SaveBar(title: "\(product.name) 이미지 \(finder.images.count)장", name: product.name, files: finder.images.map { image in { image.file } }) {
                    Button("모두 바로 올리기", systemImage: "plus") { model.add(finder.images) }
                        .disabled(isFull || finder.images.allSatisfy(model.isAdded)).help("내려받지 않고 아래 '제품 사진'에 모두 올려요. 사진은 \(Photo.maxCount)장까지예요.")
                }
                    .id(product.id)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120, maximum: 170), spacing: 10)], alignment: .leading, spacing: 12) {
                    ForEach(finder.images) { image in
                        VStack(spacing: 6) {
                            Tile(image: image.preview, fill: false)
                            Text("\(image.width) x \(image.height)").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                            addButton(image)
                            SaveButton(name: product.name) { image.file }
                        }
                    }
                }
                Text("다른 판매자가 찍은 사진일 수 있어요. 쓸 권리가 있는 사진만 써 주세요.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
    }
}

private struct ProductCard: View {
    let product: FoundProduct, isChosen: Bool, choose: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(action: choose) {
                VStack(alignment: .leading, spacing: 6) {
                    if let cover = product.cover { Tile(image: cover.preview) }
                    Text(product.name).font(.callout).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
                    Text(product.price).font(.callout.bold()).foregroundStyle(product.price.contains("원") ? .primary : .secondary).lineLimit(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityAddTraits(isChosen ? .isSelected : []).help("이미지 보기")
            HStack {
                Text(product.market).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 4)
                Link("링크 열기", destination: product.url).font(.caption).help(product.url.absoluteString).fixedSize()
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(isChosen ? Color.accentColor.opacity(0.12) : .clear))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(isChosen ? Color.accentColor : Color.secondary.opacity(0.25)))
    }
}
