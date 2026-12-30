import CoreGraphics
import Foundation

/// 명령줄에 `--이름 값`으로 적은 것.
struct Arguments {
    let list: [String]
    func has(_ flag: String) -> Bool { list.contains(flag) }
    func values(_ flag: String) -> [String] { list.indices.filter { list[$0] == flag && $0 + 1 < list.count }.map { list[$0 + 1] } }
    func value(_ flag: String) -> String { (values(flag).last ?? "").replacingOccurrences(of: "\\n", with: "\n") }

    var info: ProductInfo { ProductInfo(name: value("--name"), features: value("--features"), shipping: value("--shipping")) }
    func photos() throws -> [CGImage] {
        let photos = try values("--photo").map { path -> CGImage in
            guard let photo = Photo.load(URL(fileURLWithPath: path)) else { throw AppError("사진을 열 수 없어요: \(path)") }
            return photo.image
        }
        guard !photos.isEmpty else { throw AppError("--photo로 사진을 1장 이상 넣어 주세요.") }
        return photos
    }
    /// 음성 안내에 쓸 목소리. `--no-voice`면 nil.
    func voice() throws -> Voice? {
        if let id = values("--voice").last, !Voice.kinds.contains(where: { $0.id == id }) { throw AppError("없는 목소리예요: \(id). \(Voice.kinds.map(\.id).joined(separator: ", ")) 중에서 골라 주세요.") }
        if let speed = values("--speed").last, !(Double(speed).map(Voice.speeds.contains) ?? false) { throw AppError("--speed는 \(Voice.speeds.lowerBound)~\(Voice.speeds.upperBound) 사이로 적어 주세요.") }
        return has("--no-voice") ? nil : Voice(id: values("--voice").last ?? Settings.voiceName, speed: Double(value("--speed")) ?? Settings.voiceSpeed)
    }
}
