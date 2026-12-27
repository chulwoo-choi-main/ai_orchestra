import AppKit
import CryptoKit
import ImageIO
import UniformTypeIdentifiers

struct AppError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct ProductInfo {
    var name = ""
    var price = ""
    var features = ""
    var shipping = ""

    /// 숫자만 적으면 "12900" -> "12,900원"으로 바꾼다.
    var displayPrice: String {
        let text = price.trimmed
        let digits = text.replacingOccurrences(of: ",", with: "")
        guard !digits.isEmpty, digits.allSatisfy(\.isASCII), let value = Int(digits) else { return text }
        return value.formatted(.number.grouping(.automatic).locale(Locale(identifier: "ko_KR"))) + "원"
    }

    var featureLines: [String] {
        features.components(separatedBy: .newlines).map(\.trimmed).filter { !$0.isEmpty }
    }

    var allText: String { [name, price, displayPrice, features, shipping].joined(separator: "\n") }
}

/// 새로 만들 이미지 하나. `text`는 함께 보일 설명, `space`는 글자 자리를 위한 구도.
struct Shot { let key: String; let scene: String; let text: String; let ratio: CGFloat; let space: String }

struct ShortsCopy: Codable {
    /// 상품마다 달라지는 모양과 움직임.
    struct Design: Codable {
        var concept: String
        var background: String, accent: String, pop: String
        var type: String
        var shape: String
        var motion: String
    }
    /// 장면 하나. `visual`은 이 장면의 말에 맞춰 새로 만들 이미지의 장면이다. 글자만 나오는 장면은 비워 둔다.
    struct Scene: Codable { var layout: String; var label: String; var caption: String; var narration: String; var visual: String }
    var productName: String
    var design: Design
    var scenes: [Scene]
    var youtubeTitle: String
    var youtubeDescription: String
    var instagramCaption: String
    var hashtags: [String]
    var checkItems: [String]

    var tagLine: String {
        hashtags.map { "#" + $0.replacingOccurrences(of: "#", with: "").replacingOccurrences(of: " ", with: "") }
            .filter { $0.count > 1 }.joined(separator: " ")
    }
    var signature: String { "첫 장면 \(scenes.first?.layout ?? ""), 글씨 \(design.type), 움직임 \(design.motion), 강조색 \(design.accent), 구성 \(scenes.map(\.layout).joined(separator: ">"))" }

    /// 만들 이미지 목록. 열쇠는 장면 번호(0부터).
    var shots: [Shot] {
        scenes.enumerated().compactMap { i, s in
            guard let ratio = ShortsRenderer.imageLayouts[s.layout] else { return nil }
            let space = switch s.layout {
            case "full": "상품은 가운데와 아래쪽에 크게, 위쪽 3분의 1은 글자를 올릴 수 있게 단순한 배경으로."
            case "bottom", "sticker": "상품은 가운데와 위쪽에 크게, 아래쪽 3분의 1은 글자를 올릴 수 있게 단순한 바닥으로."
            case "circle": "상품이 한가운데에 크게. 동그랗게 잘라도 상품이 잘리지 않게."
            default: "상품이 화면의 주인공으로 크게. 상품이 가장자리에서 잘리지 않게."
            }
            return Shot(key: "\(i)", scene: s.visual, text: "\(s.caption) \(s.narration)".replacingOccurrences(of: "*", with: ""), ratio: ratio, space: space)
        }
    }

    var youtubeText: String { "\(youtubeTitle)\n\n\(youtubeDescription)\n\n\(tagLine)" }
    var instagramText: String { "\(instagramCaption)\n\n\(tagLine)" }
}

struct DetailCopy: Codable {
    struct Spec: Codable { var label: String; var value: String }
    struct FAQ: Codable { var question: String; var answer: String }
    /// 상품마다 달라지는 모양.
    struct Design: Codable {
        var concept: String
        var background: String, surface: String, accent: String, pop: String
        var type: String
        var shape: String
        var hero: String
    }
    /// 구역 하나. `scenes`는 이 구역의 설명에 맞춰 새로 만들 이미지의 장면이다.
    struct Section: Codable {
        var layout: String
        var label: String
        var title: String
        var body: String
        var items: [String]
        var scenes: [String]
    }
    var productName: String
    var headline: String
    var subheadline: String
    var heroScene: String
    var design: Design
    var sections: [Section]
    var faqs: [FAQ]
    var specs: [Spec]
    var checkItems: [String]

    /// 디자인을 한 줄로 줄인 것. 다음 상품이 같은 구성이 되지 않게 AI에게 알려 준다.
    var signature: String { "첫 화면 \(design.hero), 글씨 \(design.type), 강조색 \(design.accent), 구성 \(sections.map(\.layout).joined(separator: ">"))" }

    /// 만들 이미지 목록. 열쇠는 "hero" 또는 "구역번호-장면번호".
    private func shot(_ key: String, _ scene: String, _ text: String, _ layout: String) -> Shot {
        let space = switch layout {
        case "poster": "사진 위쪽 가장자리는 단순하고 고른 배경으로 두고, 상품은 가운데와 아래쪽에 크게."
        case "caption": "사진 아래쪽 가장자리는 단순하고 고른 바닥으로 두고, 상품은 가운데와 위쪽에 크게."
        case "circle": "상품이 한가운데에 크게. 동그랗게 잘라도 상품이 잘리지 않게."
        default: "상품이 화면의 주인공으로 크게. 상품이 가장자리에서 잘리지 않게."
        }
        return Shot(key: key, scene: scene, text: text, ratio: DetailPage.imageLayouts[layout] ?? 1, space: space)
    }
    var shots: [Shot] {
        [shot("hero", heroScene, "\(headline) \(subheadline)", design.hero)]
            + sections.enumerated().flatMap { i, s in
                s.scenes.enumerated().map { n, scene in
                    shot("\(i)-\(n)", scene, "\(s.title) \(s.body) \(s.items.indices.contains(n) && s.layout == "scenes" ? s.items[n] : "")", s.layout)
                }
            }
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

// MARK: - 사진

struct Photo: Identifiable {
    let id = UUID()
    let url: URL
    let digest: String
    let image: CGImage

    static let maxCount = 10

    /// 사진이 아니거나 손상된 파일이면 nil.
    static func load(_ url: URL) -> Photo? {
        guard let data = try? Data(contentsOf: url),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0 else { return nil }
        // 촬영 방향을 반영해서 읽는다.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 2000,
        ]
        guard let raw = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              raw.width >= 50, raw.height >= 50,
              let flat = raw.resized(to: CGSize(width: raw.width, height: raw.height)) else { return nil }
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        return Photo(url: url, digest: digest, image: flat)
    }
}

extension CGImage {
    /// 투명한 부분은 흰색으로 채운다.
    func resized(to size: CGSize) -> CGImage? {
        guard let ctx = makeContext(Int(size.width.rounded()), Int(size.height.rounded())) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: ctx.width, height: ctx.height)
        ctx.setFillColor(.white)
        ctx.fill(rect)
        ctx.interpolationQuality = .high
        ctx.draw(self, in: rect)
        return ctx.makeImage()
    }

    /// 평균 밝기(0~1).
    var brightness: Double {
        guard let ctx = makeContext(8, 8) else { return 0.5 }
        ctx.interpolationQuality = .high
        ctx.draw(self, in: CGRect(x: 0, y: 0, width: 8, height: 8))
        guard let raw = ctx.data else { return 0.5 }
        let px = raw.assumingMemoryBound(to: UInt8.self)
        var sum = 0.0
        for y in 0..<8 { for x in 0..<8 { let p = px + y * ctx.bytesPerRow + x * 4; sum += Double(p[0]) + Double(p[1]) + Double(p[2]) } }
        return sum / (64 * 3 * 255)
    }

    /// 위나 아래 가장자리의 평균 색.
    func edgeColor(top: Bool) -> RGB {
        let band = max(1, height * 6 / 100)
        guard let strip = cropping(to: CGRect(x: 0, y: top ? 0 : height - band, width: width, height: band)),
              let ctx = makeContext(8, 1) else { return .ink }
        ctx.interpolationQuality = .high
        ctx.draw(strip, in: CGRect(x: 0, y: 0, width: 8, height: 1))
        guard let raw = ctx.data else { return .ink }
        let px = raw.assumingMemoryBound(to: UInt8.self)
        func mean(_ c: Int) -> Double { (0..<8).reduce(0) { $0 + Double(px[$1 * 4 + c]) } / (8 * 255) }
        return RGB(r: mean(2), g: mean(1), b: mean(0))
    }

    /// 가장자리가 바탕색으로 자연스럽게 이어지게 한다.
    /// CSS의 반투명 막은 이미지로 바꿀 때 검게 나오므로 사진에 직접 입힌다.
    func faded(into color: RGB, top: Bool) -> CGImage {
        guard let ctx = makeContext(width, height) else { return self }
        let h = CGFloat(height)
        ctx.draw(self, in: CGRect(x: 0, y: 0, width: width, height: height))
        let stops = [1, 0.75, 0].map { color.cg.copy(alpha: $0)! }
        guard let shade = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops as CFArray, locations: [0, 0.3, 1]) else { return self }
        ctx.drawLinearGradient(shade, start: CGPoint(x: 0, y: top ? h : 0), end: CGPoint(x: 0, y: top ? h * 0.82 : h * 0.18), options: [])
        return ctx.makeImage() ?? self
    }

    func fitted(maxSide: CGFloat) -> CGImage? {
        let scale = min(1, maxSide / CGFloat(max(width, height)))
        return resized(to: CGSize(width: CGFloat(width) * scale, height: CGFloat(height) * scale))
    }

    /// 새로 그린 이미지라 촬영 위치 같은 부가 정보가 남지 않는다.
    func jpeg(quality: Double) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, self, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }
}

func makeContext(_ width: Int, _ height: Int) -> CGContext? {
    CGContext(data: nil, width: max(1, width), height: max(1, height), bitsPerComponent: 8, bytesPerRow: 0,
              space: CGColorSpace(name: CGColorSpace.sRGB)!,
              bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
}

// MARK: - 색

struct RGB {
    var r: Double, g: Double, b: Double

    init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }

    init?(hex: String) {
        let text = hex.trimmed.replacingOccurrences(of: "#", with: "")
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        self.init(r: Double(value >> 16 & 255) / 255, g: Double(value >> 8 & 255) / 255, b: Double(value & 255) / 255)
    }

    var hex: String { String(format: "#%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded())) }
    var cg: CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: 1) }
    var ns: NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }

    var luminance: Double {
        func f(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b)
    }

    func contrast(_ other: RGB) -> Double {
        let a = luminance, b = other.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    func mixed(_ other: RGB, _ amount: Double) -> RGB {
        RGB(r: r + (other.r - r) * amount, g: g + (other.g - g) * amount, b: b + (other.b - b) * amount)
    }

    /// 이 색 위에 올릴 글자색.
    var textColor: RGB { contrast(.white) >= contrast(.ink) ? .white : .ink }

    /// 바탕 위에서 읽히도록 필요한 만큼 어둡게 하거나 밝게 한다.
    func readable(on background: RGB) -> RGB {
        let target = background.textColor
        var color = self
        for _ in 0..<40 where color.contrast(background) < 4.5 { color = color.mixed(target, 0.12) }
        return color
    }

    static let white = RGB(r: 1, g: 1, b: 1)
    static let ink = RGB(r: 0.09, g: 0.10, b: 0.13)

    /// 사진에서 가장 선명한 색을 고른다. 흑백에 가까우면 짙은 회청색.
    static func dominant(in image: CGImage) -> RGB {
        guard let ctx = makeContext(40, 40) else { return .ink }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: 40, height: 40))
        guard let raw = ctx.data else { return .ink }
        let px = raw.assumingMemoryBound(to: UInt8.self)
        var bins = [(w: Double, r: Double, g: Double, b: Double)](repeating: (0, 0, 0, 0), count: 12)
        for y in 0..<40 {
            for x in 0..<40 {
                let p = px + y * ctx.bytesPerRow + x * 4
                let color = NSColor(srgbRed: CGFloat(p[2]) / 255, green: CGFloat(p[1]) / 255, blue: CGFloat(p[0]) / 255, alpha: 1)
                let s = Double(color.saturationComponent), v = Double(color.brightnessComponent)
                guard s > 0.3, v > 0.2 else { continue }
                let w = s, i = min(11, Int(color.hueComponent * 12))
                bins[i].w += w
                bins[i].r += Double(color.redComponent) * w
                bins[i].g += Double(color.greenComponent) * w
                bins[i].b += Double(color.blueComponent) * w
            }
        }
        guard let best = bins.max(by: { $0.w < $1.w }), best.w > 12 else { return RGB(r: 0.20, g: 0.27, b: 0.36) }
        return RGB(r: best.r / best.w, g: best.g / best.w, b: best.b / best.w)
    }
}

// MARK: - 저장

enum Output {
    /// Orchestra 폴더의 `results`.
    /// 앱이 들어 있는 Orchestra를 먼저 찾고, 앱을 밖으로 옮겼으면 빌드할 때 적어 둔 위치를 쓴다.
    /// 둘 다 없으면 홈 폴더의 `셀러스튜디오`에 저장한다.
    static var root: URL {
        let fm = FileManager.default
        var folder = Bundle.main.bundleURL
        while folder.path != "/" {
            folder.deleteLastPathComponent()
            if fm.fileExists(atPath: folder.appendingPathComponent("code/seller-studio/build.sh").path) {
                return folder.appendingPathComponent("results")
            }
        }
        if let built = Bundle.main.object(forInfoDictionaryKey: "OrchestraFolder") as? String, fm.fileExists(atPath: built) {
            return URL(fileURLWithPath: built).appendingPathComponent("results")
        }
        return fm.homeDirectoryForCurrentUser.appendingPathComponent("셀러스튜디오")
    }

    /// 폴더와 같은 이름의 대표 파일. 예: 딸기_2026-12-27_22꞉33.mp4
    static func file(_ ext: String, in folder: URL) -> URL { folder.appendingPathComponent("\(folder.lastPathComponent).\(ext)") }

    /// 제목_날짜_시간. 파일 이름의 `:`은 Finder에서 `/`로 보이므로 모양이 같은 `꞉`(U+A789)를 쓴다.
    private static func stamp(_ title: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd_HH\u{A789}mm"
        return "\(title)_\(f.string(from: Date()))"
    }

    /// `root/숏폼` 또는 `root/상세페이지` 안에 만든다. 이미 있는 폴더는 건드리지 않고 번호를 붙여 새로 만든다.
    static func newFolder(name: String, kind: String, root: URL = Output.root) throws -> URL {
        let safe = name.components(separatedBy: CharacterSet(charactersIn: "/\\:*?\"<>|\n\r")).joined(separator: " ").trimmed
        let base = stamp(safe.isEmpty ? "상품" : String(safe.prefix(30)).trimmed)
        let root = root.appendingPathComponent(kind)
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            for n in 1...999 {
                let url = root.appendingPathComponent(n == 1 ? base : "\(base)_\(n)")
                if FileManager.default.fileExists(atPath: url.path) { continue }
                try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
                return url
            }
        } catch {
            throw AppError("저장 폴더를 만들지 못했어요. \(root.path)에 저장할 수 있는지 확인해 주세요. (\(error.localizedDescription))")
        }
        throw AppError("같은 이름의 폴더가 너무 많아요. \(root.path)를 정리해 주세요.")
    }
}
