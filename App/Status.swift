import Core
import SwiftUI

/// Estado mostrado para a pessoa. Sempre com ícone e texto, nunca só com cor.
enum Status: Equatable {
    case idle, running, working, finished, failed(String), needsYou(String)

    /// Encerrar agora perderia trabalho em andamento.
    var isBusy: Bool {
        switch self {
        case .working, .needsYou: true
        default: false
        }
    }

    var text: String {
        switch self {
        case .idle: "Ocioso"
        case .running: "Em execução"
        case .working: "Trabalhando"
        case .finished: "Concluído"
        case .failed(let message): message.isEmpty ? "Erro" : "Erro: \(message)"
        case .needsYou(let summary): summary.isEmpty ? "Precisa de você" : summary
        }
    }

    var symbol: String {
        switch self {
        case .idle: "circle"
        case .running: "play.circle"
        case .working: "circle.dotted.circle"
        case .finished: "checkmark.circle.fill"
        case .failed: "xmark.octagon.fill"
        case .needsYou: "exclamationmark.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .idle: .secondary
        case .running, .working: .blue
        case .finished: .green
        case .failed: .red
        case .needsYou: .orange
        }
    }
}

extension Pane {
    var status: Status {
        guard agent != nil else { return remote?.showsEntry == true || command == nil ? .idle : .running }
        return switch activity {
        case .idle: .idle
        case .working: .working
        case .needsYou(let summary): .needsYou(summary)
        case .finished: .finished
        case .failed(let message): .failed(message)
        }
    }

    var symbol: String {
        switch agent {
        case .claude: "sparkle"
        case .codex: "hexagon"
        case nil: "terminal"
        }
    }

    var kind: String { agent?.name ?? "Shell" }
}

extension UInt64 {
    var megabytes: String { "\(self / 1_048_576) MB" }
}
