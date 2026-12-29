import SwiftUI

/// 판매 중인 상품을 찾고, 고른 상품의 이미지를 보여 준다. 만들기와 상관없이 언제든 쓸 수 있다.
@MainActor
final class ProductFinder: ObservableObject {
    enum State: Equatable { case idle, working(String), done, failed(String) }

    @Published private(set) var state = State.idle
    @Published private(set) var start = Date()
    @Published private(set) var result = ProductSearch.Result()
    /// 찾은 결과가 어떤 상품명의 것인지.
    @Published private(set) var word = ""

    @Published private(set) var chosen: FoundProduct?
    @Published private(set) var images: [ShopImage] = []
    @Published private(set) var isLoading = false

    private var task: Task<Void, Never>?
    private var loading: Task<Void, Never>?

    var isWorking: Bool { if case .working = state { true } else { false } }

    func find(_ name: String) {
        let name = name.trimmed
        guard !name.isEmpty, !isWorking else { return }
        start = Date()
        state = .working("쇼핑몰에서 판매 중인 상품을 찾고 있어요")
        task = Task {
            do {
                let found = try await ProductSearch.find(name) { text in Task { @MainActor in if self.isWorking { self.state = .working(text) } } }
                try Task.checkCancellation()
                loading?.cancel()
                (result, word, chosen, images, isLoading) = (found, name, nil, [], false)
                state = .done
            } catch {
                // 취소하면 전에 찾은 것을 그대로 보여 준다.
                state = error is CancellationError || Task.isCancelled ? (word.isEmpty ? .idle : .done) : .failed(error.localizedDescription)
            }
        }
    }

    func cancel() { task?.cancel() }

    /// 고른 상품의 이미지를 받는다. 다시 누르면 접는다.
    func choose(_ product: FoundProduct) {
        loading?.cancel()
        images = []
        guard chosen?.id != product.id else { chosen = nil; isLoading = false; return }
        chosen = product
        isLoading = true
        loading = Task {
            let made = await ShopPage.pictures(product.images, limit: Settings.shopImages)
            guard !Task.isCancelled else { return }
            // 작은 이미지뿐인 상품은 대표 이미지라도 보여 준다.
            images = made.isEmpty ? [product.cover].compactMap { $0 } : made
            isLoading = false
        }
    }
}
