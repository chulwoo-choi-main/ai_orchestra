import Foundation

/// "4분 5초"처럼 읽기 쉽게 쓴 시간.
func clock(_ seconds: TimeInterval) -> String {
    let s = max(0, Int(seconds))
    return s < 60 ? "\(s)초" : "\(s / 60)분 \(s % 60)초"
}

/// "오후 11:45:10"처럼 쓴 시각.
func clockTime(_ date: Date) -> String { date.formatted(Date.FormatStyle(date: .omitted, time: .standard, locale: Locale(identifier: "ko_KR"))) }
