import CoreGraphics
import Foundation

/// 검사에서 떨어진 이미지를 까닭과 함께 `results/failedImage`에 모으고, 다음 장면을 정할 때 같은 실패를 피하도록 알려 준다.
/// 이미지 모델 자체를 다시 훈련하지는 않는다. 판매자가 이미지 파일을 지우면 그 기록은 더 쓰지 않는다.
enum FailedImages {
    struct Record: Codable {
        var product: String, scene: String, reason: String, parts: String, same: Int
        enum CodingKeys: String, CodingKey { case product = "상품", scene = "장면", reason = "떨어진 까닭", parts = "상품과 견준 내용", same = "닮은 정도" }
    }

    /// 시험할 때는 결과를 저장하는 곳을 따라간다.
    nonisolated(unsafe) static var root = Output.root
    static var folder: URL { root.appendingPathComponent(Settings.failedFolder) }
    /// 제품 이미지를 만들 때 상품명을 적지 않았으면 쓰는 이름.
    static let untitled = "제품 이미지"
    private static let lock = NSLock()

    /// 저장하지 못해도 만들던 작업은 멈추지 않는다.
    static func save(_ image: CGImage, _ record: Record) {
        guard let picture = image.jpeg(quality: 0.85) else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes, .sortedKeys]
        lock.withLock {
            let fm = FileManager.default, name = Output.name(record.product)
            guard (try? fm.createDirectory(at: folder, withIntermediateDirectories: true)) != nil, let text = try? encoder.encode(record),
                  let base = (1...999).lazy.map({ folder.appendingPathComponent(String(format: "%@_%02d", name, $0)) }).first(where: { !fm.fileExists(atPath: $0.path + ".jpg") && !fm.fileExists(atPath: $0.path + ".json") })
            else { return }
            guard (try? picture.write(to: URL(fileURLWithPath: base.path + ".jpg"))) != nil else { return }
            try? text.write(to: URL(fileURLWithPath: base.path + ".json"))
        }
    }

    /// 다음 장면을 살필 때 보여 줄 지난 실패. 같은 상품의 기록을 먼저, 나머지는 최근 것부터 고른다.
    static func lessons(for product: String) -> String {
        let fm = FileManager.default
        let files = ((try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey])) ?? []).filter { $0.pathExtension == "json" && fm.fileExists(atPath: $0.deletingPathExtension().path + ".jpg") }
        func date(_ url: URL) -> Date { (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast }
        let recent = files.map { ($0, date($0)) }.sorted { $0.1 > $1.1 }.prefix(200)
        // 인쇄된 글자가 깨진 기록은 이제 사진 속 상품을 그대로 얹어 해결했으므로 배울 것이 없다. 장면만 엉뚱하게 바꾸게 한다.
        let records = recent.compactMap { try? JSONDecoder().decode(Record.self, from: Data(contentsOf: $0.0)) }.filter { !($0.same < 4 && $0.reason.contains("글자")) }
        // 상품명을 적지 않은 기록은 어떤 상품인지 모르므로 다른 상품으로 센다.
        let mine = records.filter { $0.product == product && product != untitled }.prefix(Settings.lessonsSameProduct), others = records.filter { $0.product != product || product == untitled }.prefix(Settings.lessonsOtherProducts)
        func line(_ r: Record) -> String { "- \(r.scene.prefix(220)) → \(r.reason.prefix(120))" }
        return [("같은 상품", Array(mine)), ("다른 상품", Array(others))].filter { !$0.1.isEmpty }.map { "\($0.0):\n" + $0.1.map(line).joined(separator: "\n") }.joined(separator: "\n")
    }
}
