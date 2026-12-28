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
    var features = ""
    var shipping = ""

    var featureLines: [String] {
        features.components(separatedBy: .newlines).map(\.trimmed).filter { !$0.isEmpty }
    }

    var allText: String { [name, features, shipping].joined(separator: "\n") }
}

/// 새로 만들 이미지 하나. `text`는 함께 보일 설명, `space`는 글자 자리를 위한 구도.
/// `small`은 페이지에 작게 놓이는 이미지.
struct Shot { let key: String; let scene: String; let text: String; let ratio: CGFloat; let space: String; var small = false }

/// 숏폼과 상세페이지 문구가 함께 갖춘 것.
protocol SellingCopy: Sendable {
    var productName: String { get }
    var concept: String { get }
    var productEnglish: String? { get }
    var shots: [Shot] { get }
    var checkItems: [String] { get set }
    func checked(info: ProductInfo, photos: [CGImage]) async throws -> Self
    mutating func rewrite(_ f: (_ kind: String, _ text: String) -> String)
}

extension SellingCopy {
    /// 겹치는 것을 뺀 모든 판매 문구.
    var lines: [(kind: String, text: String)] {
        var copy = self, lines: [(kind: String, text: String)] = []
        copy.rewrite { kind, text in
            if !text.trimmed.isEmpty, !lines.contains(where: { $0.text == text.trimmed }) { lines.append((kind, text.trimmed)) }
            return text
        }
        return lines
    }
}

extension ShortsCopy: SellingCopy {
    var concept: String { design.concept }
    func checked(info: ProductInfo, photos: [CGImage]) async throws -> ShortsCopy { try await CopyWriter.checked(self, info: info, photos: photos) }
}
extension DetailCopy: SellingCopy {
    var concept: String { design.concept }
    func checked(info: ProductInfo, photos: [CGImage]) async throws -> DetailCopy { try await CopyWriter.checked(self, info: info, photos: photos) }
}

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
    /// `detail`은 자막 아래에 작게 보여 줄 구체적인 정보다.
    struct Scene: Codable {
        var layout: String; var label: String; var caption: String; var detail: String?; var narration: String; var visual: String
        var sub: String { get { detail ?? "" } set { detail = newValue } }
    }
    var productName: String
    var design: Design
    var scenes: [Scene]
    /// 이미지 모델에 보낼 영어 상품 설명
    var productEnglish: String?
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
            case "full": "Product large in the center and lower part, plain simple background in the upper third."
            case "bottom", "sticker": "Product large in the center and upper part, plain simple surface in the lower third."
            case "circle": "Product large and exactly centered with some background on every side, the scene fills the whole square picture."
            default: "Product large as the hero, fully inside the frame."
            }
            return Shot(key: "\(i)", scene: s.visual, text: "\(s.caption) \(s.sub) \(s.narration)".replacingOccurrences(of: "*", with: ""), ratio: ratio, space: space)
        }
    }

    /// 사실 확인에서 할 말이 모두 지워진 장면을 뺀다. 이미지는 장면 번호로 찾으므로 번호도 함께 옮긴다.
    mutating func dropSilent(_ images: inout [String: Asset]) {
        let kept = scenes.indices.filter { !scenes[$0].narration.trimmed.isEmpty }
        guard kept.count >= 4, kept.count < scenes.count else { return }
        images = Dictionary(uniqueKeysWithValues: kept.enumerated().compactMap { new, old in images["\(old)"].map { ("\(new)", $0) } })
        scenes = kept.map { scenes[$0] }
    }

    /// 판매 문구를 모두 같은 방법으로 바꾼다.
    mutating func rewrite(_ f: (_ kind: String, _ text: String) -> String) {
        for i in scenes.indices { scenes[i].label = f("작은 말", scenes[i].label); scenes[i].caption = f("자막", scenes[i].caption); scenes[i].sub = f("작은 설명", scenes[i].sub); scenes[i].narration = f("음성", scenes[i].narration) }
        youtubeTitle = f("영상 제목", youtubeTitle); youtubeDescription = f("올릴 글", youtubeDescription); instagramCaption = f("올릴 글", instagramCaption); hashtags = hashtags.map { f("해시태그", $0) }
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
    /// 첫 화면 바로 아래에 짧게 보여 줄 확인된 장점
    var highlights: [String]?
    var heroScene: String
    /// 이미지 모델에 보낼 영어 상품 설명
    var productEnglish: String?
    /// 사람이 상품을 지니거나 드는 방법. 가구처럼 지니지 않는 상품이면 비어 있다.
    var wear: String?
    var design: Design
    var sections: [Section]
    var faqs: [FAQ]
    var specs: [Spec]
    var checkItems: [String]

    /// 판매 문구를 모두 같은 방법으로 바꾼다.
    mutating func rewrite(_ f: (_ kind: String, _ text: String) -> String) {
        headline = f("제목", headline); subheadline = f("설명", subheadline); highlights = highlights?.map { f("짧은 장점", $0) }
        for i in sections.indices {
            sections[i].label = f("작은 말", sections[i].label); sections[i].title = f("제목", sections[i].title); sections[i].body = f("본문", sections[i].body)
            sections[i].items = sections[i].items.map { f(["detail": "디테일", "compare": "비교", "number": "숫자", "size": "치수"][sections[i].layout] ?? "항목", $0) }
        }
        for i in faqs.indices { faqs[i].question = f("질문", faqs[i].question); faqs[i].answer = f("답", faqs[i].answer) }
        for i in specs.indices { specs[i].value = f("상품 정보", specs[i].value) }
    }

    /// 디자인을 한 줄로 줄인 것. 다음 상품이 같은 구성이 되지 않게 AI에게 알려 준다.
    var signature: String { "첫 화면 \(design.hero), 글씨 \(design.type), 강조색 \(design.accent), 구성 \(sections.map(\.layout).joined(separator: ">"))" }

    /// 만들 이미지 목록. 열쇠는 "hero" 또는 "구역번호-장면번호".
    private func shot(_ key: String, _ scene: String, _ text: String, _ layout: String) -> Shot {
        let space = switch layout {
        case "poster": "Plain even background along the top edge, product large in the center and lower part."
        case "caption": "Plain even surface along the bottom edge, product large in the center and upper part."
        case "circle": "Product large and exactly centered with some background on every side, the scene fills the whole square picture."
        case "gallery": "Close detail shot."
        case "worn": "The product is large, unobstructed and faces the camera; any person is cropped below the chin or seen from behind."
        case "detail": "The whole product fills most of the frame, simple soft plain background."
        case "part": "Extreme close-up macro shot, the camera only a few centimeters away: this one part alone fills the entire frame, the rest of the product is cut off outside the frame, soft blurred background."
        case "size": "The whole product alone, straight front view, centered with even space around it, on a seamless pure white studio background with a soft shadow, no props."
        default: "Product large as the hero, fully inside the frame."
        }
        let scene = layout == "size" ? "The same product standing alone on a seamless pure white studio background, straight front view" : scene
        return Shot(key: key, scene: scene, text: text, ratio: DetailPage.imageLayouts[layout] ?? 1, space: space, small: key != "hero" && ["split", "scenes", "gallery", "detail", "part"].contains(layout))
    }
    var shots: [Shot] {
        [shot("hero", heroScene, "\(headline) \(subheadline)", design.hero)]
            + sections.enumerated().flatMap { i, s in
                s.scenes.enumerated().map { n, scene in
                    shot("\(i)-\(n)", scene, "\(s.title) \(s.body) \(s.items.indices.contains(n) && DetailPage.photoLists.contains(s.layout) ? s.items[n] : "")", s.layout == "detail" && n > 0 ? "part" : s.layout)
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

    /// 한 가지 색 상품의 채도를 사진에서 읽은 색에 맞춘다. 이미지 모델은 같은 상품도 바랜 색이나 진한 색으로 그릴 때가 있다.
    /// 상품과 같은 계열의 색만 바꾸므로 배경은 거의 그대로다. 상품이 잘 안 보이거나 차이가 작으면 손대지 않는다. 회색에 가깝게 바랜 이미지는 살리면 얼룩이 지므로 조금만 올린다.
    func toned(to color: RGB) -> CGImage {
        guard let hue = color.hue, let ctx = makeContext(width, height) else { return self }
        ctx.draw(self, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let raw = ctx.data else { return self }
        let px = raw.assumingMemoryBound(to: UInt8.self), row = ctx.bytesPerRow
        /// 색상 차이 20도까지는 모두, 40도까지는 조금씩 줄여 가며 바꾼다.
        func weight(_ p: UnsafeMutablePointer<UInt8>) -> (weight: Double, saturation: Double) {
            let b = Double(p[0]), g = Double(p[1]), r = Double(p[2]), top = max(r, g, b), range = top - min(r, g, b)
            guard top > 25, range > 0, range / top > 0.06 else { return (0, 0) }
            let h = (top == r ? (g - b) / range : top == g ? (b - r) / range + 2 : (r - g) / range + 4) * 60
            let gap = abs((h - hue + 540).truncatingRemainder(dividingBy: 360) - 180)
            return (min(1, max(0, (40 - gap) / 20)), range / top)
        }
        var found: [Double] = []
        for y in stride(from: 0, to: height, by: 4) {
            for x in stride(from: 0, to: width, by: 4) {
                let p = px + y * row + x * 4, w = weight(p)
                // 아주 밝은 곳은 상품보다 하늘이나 창문의 빛일 때가 많다.
                if w.weight == 1, max(p[0], p[1], p[2]) < 217 { found.append(w.saturation) }
            }
        }
        guard found.count * 16 > width * height / 33 else { return self }
        let ratio = min(1.3, max(0.5, color.saturation / found.sorted()[found.count / 2]))
        guard abs(ratio - 1) > 0.12 else { return self }
        for y in 0..<height {
            for x in 0..<width {
                let p = px + y * row + x * 4, w = weight(p)
                guard w.weight > 0 else { continue }
                // 밝기는 그대로 두고 회색에서 멀어지거나 가까워지게 한다. 밝기까지 바꾸면 흰 배경에 얼룩이 진다.
                let k = 1 + (ratio - 1) * w.weight, grey = 0.114 * Double(p[0]) + 0.587 * Double(p[1]) + 0.299 * Double(p[2])
                for c in 0..<3 { p[c] = UInt8(min(255, max(0, grey + (Double(p[c]) - grey) * k))) }
            }
        }
        return ctx.makeImage() ?? self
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

    /// 긴 변을 이 크기에 맞춘다. 작으면 키운다.
    func scaled(maxSide: CGFloat) -> CGImage? {
        let scale = maxSide / CGFloat(max(width, height))
        return resized(to: CGSize(width: (CGFloat(width) * scale).rounded(), height: (CGFloat(height) * scale).rounded()))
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

    var saturation: Double { let top = max(r, g, b); return top > 0 ? (top - min(r, g, b)) / top : 0 }

    /// 색상환 각도(0~360). 회색에 가까우면 없다.
    var hue: Double? {
        let top = max(r, g, b), range = top - min(r, g, b)
        guard top > 0, range / top > 0.2 else { return nil }
        let h = top == r ? (g - b) / range : top == g ? (b - r) / range + 2 : (r - g) / range + 4
        return (h * 60 + 360).truncatingRemainder(dividingBy: 360)
    }

    /// 영어로 부르는 큰 색 이름. 갈색, 베이지처럼 한 낱말로 부르기 애매한 계열은 없다.
    var family: String? {
        guard let hue else { return nil }
        return switch hue { case 75..<170: "green"; case 185..<250: "blue"; case 255..<295: "purple"; default: nil }
    }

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
