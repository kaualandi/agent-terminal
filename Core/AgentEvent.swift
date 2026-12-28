import Foundation

/// Evento no formato do plugin `claude-code-warp`, recebido por OSC 777 com o título `warp://cli-agent`.
/// O do Claude vem dos hooks do app, em `claude-events.jq`. O do Codex, do plugin `codex-warp`, se a pessoa o instalou.
/// Qualquer programa pode imitar: serve para mostrar estado, nunca para autorizar algo.
public struct AgentEvent: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case sessionStarted
        case promptSubmitted(String)
        case toolCompleted
        case permissionRequested(summary: String, tool: String)
        case waiting(String)
        case stopped(response: String, pendingTasks: Int)
        case failed(String)
        case interrupted
    }

    public static let channel = "warp://cli-agent"

    public let kind: Kind
    public let agent: String
    public let sessionID: String
    public let directory: String

    private struct Payload: Decodable {
        var event: String
        var agent, session_id, cwd, summary, tool_name, query, response, error_type: String?
        var background_task_count, session_cron_count: Int?
    }

    public init?(body: String) {
        guard let payload = try? JSONDecoder().decode(Payload.self, from: Data(body.utf8)) else { return nil }
        switch payload.event {
        case "session_start": kind = .sessionStarted
        case "prompt_submit": kind = .promptSubmitted(payload.query ?? "")
        case "tool_complete": kind = .toolCompleted
        case "permission_request": kind = .permissionRequested(summary: Self.request(payload.summary ?? "", tool: payload.tool_name ?? ""), tool: payload.tool_name ?? "")
        case "idle_prompt", "agent_needs_input": kind = .waiting(payload.summary ?? "")
        case "stop":
            kind = .stopped(response: payload.response ?? "", pendingTasks: (payload.background_task_count ?? 0) + (payload.session_cron_count ?? 0))
        case "stop_failure": kind = .failed(payload.response ?? payload.error_type ?? "")
        case "interrupted": kind = .interrupted
        default: return nil
        }
        agent = payload.agent ?? "claude"
        sessionID = payload.session_id ?? ""
        directory = payload.cwd ?? ""
    }

    /// O plugin manda "Wants to run Bash: npm test". Aqui vira "Quer rodar npm test".
    private static func request(_ summary: String, tool: String) -> String {
        guard let range = summary.range(of: "Wants to run \(tool)", options: .anchored) else { return summary }
        let detail = summary[range.upperBound...].drop { $0 == ":" || $0 == " " }
        return tool == "Bash" && !detail.isEmpty ? "Quer rodar \(detail)" : "Quer usar \(tool)" + (detail.isEmpty ? "" : ": \(detail)")
    }
}
