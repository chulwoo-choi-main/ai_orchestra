import AppKit
import SwiftUI

/// 이 Mac에 설치된 모든 폰트에서 이름으로 찾아 고르는 칸.
struct FontPicker: View {
    @Binding var family: String
    /// 아무것도 고르지 않았을 때 쓰이는 폰트의 이름.
    let plain: String
    @State private var isOpen = false

    var body: some View {
        Button { isOpen = true } label: {
            HStack {
                Text(family.isEmpty ? plain : PageFont.name(family)).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down").imageScale(.small).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity)
        }
        .accessibilityLabel("폰트").accessibilityValue(family.isEmpty ? plain : PageFont.name(family))
        .popover(isPresented: $isOpen, arrowEdge: .trailing) { FontList(family: $family, plain: plain) }
    }
}

private struct FontList: View {
    @Binding var family: String
    let plain: String
    @State private var word = ""
    @State private var fonts: [PageFont] = []
    @FocusState private var isSearching: Bool

    var body: some View {
        let found = fonts.filter { $0.matches(word) }
        VStack(alignment: .leading, spacing: 8) {
            TextField("폰트 이름 찾기", text: $word).textFieldStyle(.roundedBorder).focused($isSearching)
            ScrollViewReader { scroll in
                List(selection: Binding<String?> { family } set: { if let new = $0 { family = new } }) {
                    if word.trimmed.isEmpty { Text("처음대로 (\(plain))").tag("") }
                    ForEach(PageFont.Kind.allCases, id: \.self) { kind in
                        let group = found.filter { $0.kind == kind }
                        if !group.isEmpty {
                            Section("\(kind.rawValue) \(group.count)개") { ForEach(group) { FontRow(font: $0).tag($0.family) } }
                        }
                    }
                }
                .overlay {
                    if found.isEmpty, !fonts.isEmpty {
                        Text("이 Mac에 없는 폰트예요.\n서체 관리자 앱에 설치하면 여기에 나와요.").font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).padding()
                    }
                }
                .onAppear {
                    // 앱을 켜 둔 채 설치한 폰트도 나오게 열 때마다 읽는다.
                    fonts = PageFont.installed()
                    isSearching = true
                    DispatchQueue.main.async { scroll.scrollTo(family, anchor: .center) }
                }
            }
            Text("폰트에 한글이 없으면 한글은 페이지 폰트로 보여요.").font(.caption).foregroundStyle(.secondary)
        }
        .padding(12).frame(width: 340, height: 460)
    }
}

private struct FontRow: View {
    let font: PageFont

    var body: some View {
        HStack(spacing: 10) {
            Text(font.name).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 4)
            if let sample = font.kind.sample, let face = PageFont.face(font.family, 15) {
                Text(sample).font(Font(face)).lineLimit(1).fixedSize().foregroundStyle(.secondary).accessibilityHidden(true)
            }
        }
        // 위아래가 아주 긴 폰트도 줄 높이를 바꾸지 않게 한다.
        .frame(height: 24).clipped()
    }
}

struct PageFont: Identifiable {
    enum Kind: String, CaseIterable {
        case korean = "한글", latin = "영문과 숫자", other = "다른 언어와 기호"
        var sample: String? { self == .korean ? "가나다 Aa1" : self == .latin ? "Aa Bb 123" : nil }
    }

    let family: String, name: String, kind: Kind
    var id: String { family }

    func matches(_ word: String) -> Bool {
        let word = Self.plain(word)
        return word.isEmpty || [name, family, spoken].contains { Self.plain($0).contains(word) }
    }

    /// 폰트에 한글 이름이 들어 있지 않아도 한글로 찾을 수 있게 한다.
    private var spoken: String { family.replacingOccurrences(of: "Pretendard", with: "프리텐다드") }

    private static func plain(_ text: String) -> String { text.lowercased().filter { !$0.isWhitespace } }

    /// CSS의 font-family에서 이 Mac에 있어 실제로 보이는 첫 폰트의 이름.
    static func used(in list: String) -> String {
        let families = list.split(separator: ",").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " \"'")) }
        let found = families.first { NSFontManager.shared.availableMembers(ofFontFamily: $0)?.isEmpty == false }
        return found.map(name) ?? "맥 기본 폰트"
    }

    static func name(_ family: String) -> String { NSFontManager.shared.localizedName(forFamily: family, face: nil) }

    static func face(_ family: String, _ size: CGFloat) -> NSFont? { NSFont(descriptor: NSFontDescriptor(fontAttributes: [.family: family]), size: size) }

    @MainActor private static var last: [PageFont] = []

    @MainActor static func installed() -> [PageFont] {
        let families = NSFontManager.shared.availableFontFamilies.filter { !$0.hasPrefix(".") }
        if Set(families) == Set(last.map(\.family)) { return last }
        last = families.map { family in
            let set = face(family, 12)?.coveredCharacterSet ?? CharacterSet()
            let kind: Kind = "가한글".unicodeScalars.allSatisfy(set.contains) ? .korean : "Aa1".unicodeScalars.allSatisfy(set.contains) ? .latin : .other
            return PageFont(family: family, name: name(family), kind: kind)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        return last
    }
}
