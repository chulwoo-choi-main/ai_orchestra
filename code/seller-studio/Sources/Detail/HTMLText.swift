import CoreGraphics
import Foundation

/// 문구와 사진을 HTML에 넣을 수 있는 글로 바꾼다.
enum HTMLText {
    static func source(_ image: CGImage) -> String {
        "data:image/jpeg;base64," + (image.fitted(maxSide: 1600)?.jpeg(quality: 0.88) ?? Data()).base64EncodedString()
    }

    static func esc(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    /// `*강조*`로 감싼 말을 강조색으로 보여 준다.
    static func rich(_ text: String) -> String {
        esc(text.trimmed).replacing(#/\*([^*\n]+)\*/#) { "<em>\($0.output.1)</em>" }.replacingOccurrences(of: "*", with: "").replacingOccurrences(of: "\n", with: "<br>")
    }
}
