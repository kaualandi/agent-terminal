import Foundation

/// Título que o agente põe no terminal. Mostra o que os hooks não avisam: interrupção, falha e resposta a um pedido.
public struct AgentTitle: Equatable, Sendable {
    public let isBusy: Bool
    public let isAsking: Bool
    /// Nome da tarefa, sem a animação e sem a pasta que o Codex acrescenta.
    public let name: String

    public init(_ raw: String) {
        let first = raw.unicodeScalars.first?.value ?? 0
        isBusy = (0x2801...0x28FF).contains(first) || (0x25D0...0x25D3).contains(first)
        isAsking = raw.contains("Action Required")
        var parts = raw.components(separatedBy: " | ")
        if isAsking { parts.removeFirst() }
        if parts.count > 1 { parts.removeLast() }
        name = String(parts.joined(separator: " | ").drop { !$0.isLetter && !$0.isNumber })
    }
}
