import Foundation

/// Pedido de permissão que o hook do Claude Code ou do Codex manda para a ilha.
public struct PermissionRequest: Equatable, Sendable {
    public let tool: String
    /// Tudo o que vai ser aprovado, por inteiro e sem caractere invisível.
    public let detail: String

    /// Perguntas e planos precisam de uma resposta que só o terminal sabe receber.
    private static let onlyInTerminal: Set = ["AskUserQuestion", "ExitPlanMode"]

    /// `nil` quando a ilha não consegue mostrar o pedido. Nesse caso, quem decide é o terminal.
    public init?(_ data: Data) {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any], object["hook_event_name"] as? String == "PermissionRequest",
              let tool = object["tool_name"] as? String, let input = object["tool_input"] as? [String: Any] else { return nil }
        self.init(tool: tool, input: input)
    }

    public init?(tool: String, input: [String: Any]) {
        guard !Self.onlyInTerminal.contains(tool) else { return nil }
        var lines: [String] = []
        var rest = input
        // A descrição é escrita pelo próprio agente, então não serve de base para aprovar.
        rest["description"] = nil
        if let command = rest.removeValue(forKey: "command") as? String { lines.append(command) }
        for (key, value) in rest.sorted(by: { $0.key < $1.key }) {
            let text = value as? String ?? (try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .sortedKeys])).map { String(decoding: $0, as: UTF8.self) } ?? "\(value)"
            lines.append("\(key): \(text)")
        }
        guard !lines.isEmpty else { return nil }
        self.tool = Self.visible(tool)
        detail = Self.visible(lines.joined(separator: "\n"))
    }

    public var isCommand: Bool { tool == "Bash" }

    /// Mostra o código do que não aparece na tela ou inverte a ordem do texto, para o comando lido ser o que roda.
    public static func visible(_ text: String) -> String {
        text.unicodeScalars.reduce(into: "") { result, scalar in
            switch scalar.properties.generalCategory {
            case .control where scalar != "\n" && scalar != "\t", .format, .lineSeparator, .paragraphSeparator, .privateUse, .unassigned:
                result += "\\u{\(String(scalar.value, radix: 16))}"
            default: result.unicodeScalars.append(scalar)
            }
        }
    }

    public enum Decision: String, Sendable { case allow, deny, pass }
}
