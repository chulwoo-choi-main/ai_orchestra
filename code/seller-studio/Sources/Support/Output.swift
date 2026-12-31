import Foundation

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
                return folder.appendingPathComponent(Settings.resultsFolder)
            }
        }
        if let built = Bundle.main.object(forInfoDictionaryKey: "OrchestraFolder") as? String, fm.fileExists(atPath: built) {
            return URL(fileURLWithPath: built).appendingPathComponent(Settings.resultsFolder)
        }
        return Settings.fallbackFolder
    }

    /// 상세페이지를 모아 두는 폴더.
    static let detail = "상세페이지"

    /// 폴더와 같은 이름의 대표 파일. 예: 딸기_2026-12-27_22꞉33.mp4
    static func file(_ ext: String, in folder: URL) -> URL { folder.appendingPathComponent("\(folder.lastPathComponent).\(ext)") }

    /// 제목_날짜_시간. 파일 이름의 `:`은 Finder에서 `/`로 보이므로 모양이 같은 `꞉`(U+A789)를 쓴다.
    private static func stamp(_ title: String) -> String { "\(title)_\(clock.string(from: Date()))" }
    private static var clock: DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd_HH\u{A789}mm"
        return f
    }

    /// `제목_날짜_시간`이나 뒤에 번호가 붙은 폴더 이름을 제목과 만든 때로 나눈다.
    static func parts(_ name: String) -> (title: String, date: Date)? {
        guard let found = name.wholeMatch(of: #/(.+)_(\d{4}-\d{2}-\d{2}_\d{2}\x{A789}\d{2})(_\d+)?/#), let date = clock.date(from: String(found.2)) else { return nil }
        return (String(found.1), date)
    }

    /// 파일 이름에 쓸 수 없는 글자를 뺀 `제목_날짜_시간`.
    static func name(_ title: String) -> String {
        let safe = title.components(separatedBy: CharacterSet(charactersIn: "/\\:*?\"<>|\n\r")).joined(separator: " ").trimmed
        return stamp(safe.isEmpty ? "상품" : String(safe.prefix(30)).trimmed)
    }

    /// `root/숏폼` 또는 `root/상세페이지` 안에 만든다. 이미 있는 폴더는 건드리지 않고 번호를 붙여 새로 만든다.
    static func newFolder(name: String, kind: String, root: URL = Output.root) throws -> URL {
        let base = Output.name(name)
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
