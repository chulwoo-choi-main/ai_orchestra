import AppKit
import SwiftUI

/// 고른 글자의 내용과 모양을 고치거나, 누른 자리에 새 글자를 적는 칸.
struct TextEditPanel: View {
    @ObservedObject var model: AppModel
    let cut: PageCut
    @Binding var chosen: Int?
    let fresh: NewText?

    var body: some View {
        if model.isOpeningTexts {
            HStack(spacing: 8) { ProgressView().controlSize(.small); Text("글자를 읽고 있어요.").font(.callout).foregroundStyle(.secondary) }
        } else if let sheet = model.detailSheet {
            if let chosen, let spot = cut.texts[chosen]?.spot ?? (fresh?.id == chosen ? fresh?.spot : nil) {
                fields(PageText(id: chosen, spot: spot, fonts: sheet.fonts), cut.texts[chosen] ?? TextEdit(), sheet, spot)
                    .onChange(of: chosen) { old, _ in model.dropBlankText(old) }
                    .onDisappear { model.dropBlankText(chosen) }
            } else if let chosen, let text = sheet.texts[chosen] { fields(text, cut.texts[chosen] ?? TextEdit(), sheet) } else {
                Text("고칠 글자를 누르거나, 글자를 넣고 싶은 빈 곳을 누르세요. 새로 넣은 글자는 끌어서 옮길 수 있어요.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                // 비운 글자는 페이지에서 누를 수 없으므로 여기서 되살린다.
                let gone = cut.texts.filter { $0.value.text?.trimmed.isEmpty == true }.keys.sorted().compactMap { sheet.texts[$0] }
                if !gone.isEmpty {
                    Text("뺀 글자").font(.headline)
                    ForEach(gone, id: \.id) { text in
                        HStack {
                            Text(text.text).lineLimit(1).truncationMode(.tail)
                            Spacer()
                            Button("다시 넣기") { model.editText(text.id, "다시 넣기") { $0.text = nil } }.controlSize(.small)
                        }
                    }
                }
            }
        }
    }

    private func fields(_ text: PageText, _ edit: TextEdit, _ sheet: TextSheet, _ spot: TextSpot? = nil) -> some View {
        /// 원래 모양으로 돌리면 고친 것으로 치지 않는다. 빨리 쳐도 어긋나지 않게 읽을 때마다 지금 값을 본다.
        func bind<T: Equatable>(_ step: String, _ path: WritableKeyPath<TextEdit, T?>, _ old: T) -> Binding<T> {
            Binding { model.detailCut?.texts[text.id]?[keyPath: path] ?? old } set: { new in model.editText(text.id, step) { $0[keyPath: path] = new == old ? nil : new; $0.spot = $0.spot ?? spot } }
        }
        let size = bind("크기", \.size, text.size), now = edit.text ?? text.text
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                WordsField(words: bind("내용", \.text, text.text), startsTyping: spot != nil).id(text.id).frame(height: 92).padding(4)
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.secondary.opacity(0.35)))
                Text(verbatim: now.trimmed.isEmpty ? spot != nil ? "이 자리에 넣을 글자를 적으세요." : "비워 두면 이 글자가 페이지에서 빠져요." : "*별표*로 감싼 말은 강조한 모양으로 보여요.").font(.caption).foregroundStyle(.secondary)
                let risky = sheet.health?.banned(in: now) ?? []
                if !risky.isEmpty { Text("건강기능식품 광고에 쓸 수 없는 말이 있어요: \(risky.joined(separator: ", "))").font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
            }
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow {
                    Text("크기")
                    HStack(spacing: 8) {
                        // 원래 크기가 아주 큰 숫자도 있어 범위를 거기에 맞춘다.
                        Slider(value: Binding { size.wrappedValue } set: { size.wrappedValue = $0.rounded() }, in: 12...max(160, text.size * 1.5)).accessibilityLabel("글자 크기")
                        TextField("크기", value: Binding { size.wrappedValue } set: { size.wrappedValue = min(400, max(8, $0)) }, format: .number.precision(.fractionLength(0))).textFieldStyle(.roundedBorder).labelsHidden().frame(width: 52)
                    }
                }
                GridRow {
                    Text("색상")
                    ColorField(name: "색상", hex: bind("색상", \.color, text.color)).id("\(text.id) 색상")
                }
                if let accent = text.accent {
                    GridRow {
                        Text("강조색")
                        ColorField(name: "강조한 말 색상", hex: bind("강조색", \.accent, accent)).id("\(text.id) 강조색")
                    }
                }
                GridRow {
                    Text("폰트")
                    FontPicker(family: bind("폰트", \.font, ""), plain: PageFont.used(in: text.fonts))
                }
                GridRow {
                    Text("진하기")
                    Picker("진하기", selection: bind("진하기", \.weight, text.weight)) {
                        ForEach(Self.weights(text.weight), id: \.0) { Text($0.1).tag($0.0) }
                    }.labelsHidden()
                }
                GridRow {
                    Text("기울임")
                    Toggle("기울임", isOn: bind("기울임", \.italic, text.italic)).labelsHidden().toggleStyle(.switch).controlSize(.small)
                }
            }
            if spot == nil { Button("이 글자 원래대로") { model.editText(text.id, "원래대로") { $0 = TextEdit() } }.disabled(edit.isEmpty) }
            else { Button("이 글자 지우기") { chosen = nil; model.editText(text.id, "지우기") { $0 = TextEdit() } } }
        }
    }

    private static func weights(_ own: Int) -> [(Int, String)] {
        let list = [(200, "아주 가늘게"), (300, "가늘게"), (400, "보통"), (500, "조금 굵게"), (600, "중간 굵게"), (700, "굵게"), (800, "더 굵게"), (900, "아주 굵게")]
        return list.contains { $0.0 == own } ? list : (list + [(own, "원래 굵기")]).sorted { $0.0 < $1.0 }
    }
}

/// 색을 눌러 고르거나 #RRGGBB로 적는 칸.
private struct ColorField: View {
    let name: String
    @Binding var hex: String
    @State private var typed = ""

    var body: some View {
        HStack(spacing: 10) {
            ColorPicker(name, selection: Binding { Color(nsColor: RGB(hex: hex)?.ns ?? .black) } set: { new in
                guard let c = NSColor(new).usingColorSpace(.sRGB) else { return }
                hex = RGB(r: c.redComponent, g: c.greenComponent, b: c.blueComponent).hex.lowercased()
            }, supportsOpacity: false).labelsHidden()
            TextField("#000000", text: $typed).textFieldStyle(.roundedBorder).font(.body.monospacedDigit()).frame(width: 88).accessibilityLabel("\(name) 코드")
        }
        .onAppear { typed = hex }
        // 적는 중인 글은 두고, 다른 곳에서 바뀐 색만 옮겨 적는다.
        .onChange(of: hex) { if Self.code(typed) != hex { typed = hex } }
        .onChange(of: typed) { if let code = Self.code(typed), code != hex { hex = code } }
    }

    private static func code(_ text: String) -> String? {
        let code = text.trimmed.lowercased().drop { $0 == "#" }
        return code.count == 6 && code.allSatisfy(\.isHexDigit) ? "#" + code : nil
    }
}
