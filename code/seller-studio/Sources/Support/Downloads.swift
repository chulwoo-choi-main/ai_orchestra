import Foundation

/// 이미지를 맥의 다운로드 폴더에 저장한다. 이미 있는 파일은 덮어쓰지 않고 번호를 올린다.
enum Downloads {
    static var folder: URL { FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0] }

    /// 저장한 파일을 돌려준다. 이름은 `상품명_01.jpg`처럼 붙인다.
    static func save(_ files: [(data: Data, ext: String)], name: String, to folder: URL = folder) throws -> [URL] {
        let clean = name.components(separatedBy: CharacterSet(charactersIn: "/\\:*?\"<>|\n\r")).joined(separator: " ").trimmed
        let base = clean.isEmpty ? "제품 이미지" : String(clean.prefix(40)).trimmed
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var number = 0
            return try files.map { file in
                var url: URL
                repeat {
                    number += 1
                    url = folder.appendingPathComponent(String(format: "%@_%02d.%@", base, number, file.ext))
                } while FileManager.default.fileExists(atPath: url.path)
                try file.data.write(to: url, options: .withoutOverwriting)
                return url
            }
        } catch { throw AppError("다운로드 폴더에 저장하지 못했어요. (\(error.localizedDescription))") }
    }
}
