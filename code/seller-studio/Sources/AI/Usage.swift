import Foundation

/// AI마다 남은 사용 한도. 세 프로그램이 알려 주는 값을 읽기만 하고, AI에게 질문하지 않아서 한도를 쓰지 않는다.
/// 서비스가 토큰 수는 알려 주지 않으므로 남은 비율로 보여 준다.
struct AIUsage: Sendable {
    /// 한도 하나. `span`은 "5시간", "1주일" 같은 기간, `left`는 남은 비율(0~100)이다.
    struct Limit: Sendable, Hashable { let span: String; let left: Int; let reset: Date? }
    enum State: Sendable { case limits([Limit]), problem(String) }

    static func read(_ ai: Assistant) async -> State {
        do {
            let limits = try await Tool.withFolder { dir in
                switch ai {
                case .codex: try await codex(dir)
                case .claude: try await claude(dir)
                case .gemini: try await gemini(dir)
                }
            }
            return limits.isEmpty ? .problem("확인 안 됨") : .limits(limits)
        } catch let failure as Assistant.Failure {
            let reason = switch failure.kind { case .missing: "설치 안 됨"; case .login: "로그인 필요"; case .offline: "인터넷 연결 안 됨"; default: "확인 안 됨" }
            return .problem(reason)
        } catch { return .problem("확인 안 됨") }
    }

    static func missing(_ ai: Assistant) -> Assistant.Failure { .init(kind: .missing, text: "\(ai.rawValue)가 설치되어 있지 않아요.") }

    static func login(_ ai: Assistant) -> Assistant.Failure { .init(kind: .login, text: "\(ai.rawValue)에 로그인되어 있지 않아요.") }

    /// 조금이라도 남았으면 0%로 보이지 않게 한다.
    static func left(used: Double) -> Int { used >= 100 ? 0 : min(100, max(1, Int((100 - used).rounded()))) }
}
