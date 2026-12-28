import Foundation

/// 명령줄로 시험할 때만 화면에 남기는 기록. 앱에서는 아무것도 하지 않는다.
enum CommandLog {
    static let isOn = CommandLine.arguments.contains("--cli")
    static func note(_ text: @autoclosure () -> String) { if isOn { print(text()) } }
}
