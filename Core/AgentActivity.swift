import Foundation

public enum Agent: String, Codable, Sendable {
    case claude, codex

    /// O instalador do Claude usa `…/claude/versions/2.1.0`, então o nome do arquivo não basta.
    public init?(executable path: String) {
        let name = path.split(separator: "/").last ?? ""
        if name == "claude" || path.contains("/claude/versions/") { self = .claude }
        else if name == "codex" || name.hasPrefix("codex-") { self = .codex }
        else { return nil }
    }

    public var name: String { self == .claude ? "Claude" : "Codex" }
}

/// O que um agente está fazendo, calculado só a partir dos eventos dele.
public enum AgentActivity: Equatable, Sendable {
    case idle
    case working
    case needsYou(String)
    case finished
    case failed(String)

    public mutating func apply(_ event: AgentEvent.Kind) {
        switch event {
        case .sessionStarted, .interrupted: self = .idle
        case .promptSubmitted, .toolCompleted: self = .working
        case .permissionRequested(let summary, _): self = .needsYou(summary)
        // Lembrete de inatividade depois do fim: não rebaixa "concluído" para "precisa de você".
        case .waiting(let summary): if self != .finished { self = .needsYou(summary) }
        case .stopped(_, let pending): self = pending > 0 ? .working : .finished
        case .failed(let message): self = .failed(message)
        }
    }
}
