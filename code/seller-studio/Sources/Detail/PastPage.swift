import CoreGraphics
import Foundation
import ImageIO

/// 결과 폴더에 남아 있는, 전에 만든 상세페이지.
struct PastPage: Identifiable, Hashable, Sendable {
    let folder: URL, title: String, date: Date
    var id: URL { folder }
    var when: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.dateFormat = "yyyy년 M월 d일 a h:mm"
        return f.string(from: date)
    }
    var isEdited: Bool { PageCut.hasBackup(folder) }

    /// 미리보기와 나눈 이미지가 모두 있어 편집할 수 있는 폴더만 읽는다.
    init?(_ folder: URL) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: Output.file("jpg", in: folder).path), fm.fileExists(atPath: Self.first(folder).path) else { return nil }
        let made = (try? folder.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast
        self.folder = folder
        (title, date) = Output.parts(folder.lastPathComponent) ?? (folder.lastPathComponent, made)
    }

    /// 새로 만든 것부터.
    static func all(in root: URL = Output.root) -> [PastPage] {
        let kind = root.appendingPathComponent(Output.detail)
        return ((try? FileManager.default.contentsOfDirectory(at: kind, includingPropertiesForKeys: [.creationDateKey], options: .skipsHiddenFiles)) ?? []).compactMap(PastPage.init)
            .sorted { $0.date == $1.date ? $0.folder.lastPathComponent.localizedStandardCompare($1.folder.lastPathComponent) == .orderedDescending : $0.date > $1.date }
    }

    private static func first(_ folder: URL) -> URL { folder.appendingPathComponent(PageCut.slices).appendingPathComponent("01.jpg") }

    /// 목록에서 알아볼 수 있게 첫 화면을 작게 읽는다.
    func cover() -> CGImage? {
        CGImageSourceCreateWithURL(Self.first(folder) as CFURL, nil).flatMap {
            CGImageSourceCreateThumbnailAtIndex($0, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 240] as CFDictionary)
        }
    }
}
