import SwiftUI

/// 상품 찾기 → 사진 올리기 → 필터 고르기 → 만든 이미지 내려받기를 위에서 아래로 따라간다.
struct ProductImageTab: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ScrollViewReader { page in
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    FindSection(model: model, finder: model.finder)
                    UploadSection(model: model)
                    FilterSection(model: model) { withAnimation { page.scrollTo("results", anchor: .bottom) } }
                    ShootResults(model: model).id("results")
                }
                // 글 칸의 파란 테두리가 잘리지 않게 한다.
                .padding(.horizontal, 4).padding(.top, 4).padding(.bottom, 20)
            }
            // 다 만들면 결과가 바로 보이게 한다.
            .onChange(of: model.shootRun.phase) { old, new in if old.isWorking, !new.isWorking { withAnimation { page.scrollTo("results", anchor: .top) } } }
        }
    }
}
