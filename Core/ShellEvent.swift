import Foundation

/// Evento da nossa integração de shell, recebido por OSC 777.
public enum ShellEvent: Equatable, Sendable {
    case prompt(directory: String)
    case started(command: String, directory: String)
    case finished(exitCode: Int)
    /// O shell espera um comando. `text` vem preenchido quando ele devolve a linha para revisão.
    case ready(text: String)
    case names(Set<String>, historyFile: String)
    /// Só do servidor, onde o app não tem como ler os arquivos.
    case history([String])
    case files([String], in: String)
    case unsupported

    public static let channel = "agent-terminal://shell"

    /// `token;evento;chave=valor;…` com valores codificados em %XX. Devolve `nil` se o segredo não bate.
    public init?(body: String, token: String) {
        let parts = body.split(separator: ";", omittingEmptySubsequences: false)
        guard parts.count >= 2, !token.isEmpty, parts[0] == token else { return nil }
        var fields: [Substring: String] = [:]
        for part in parts.dropFirst(2) {
            guard let separator = part.firstIndex(of: "=") else { continue }
            fields[part[..<separator]] = String(part[part.index(after: separator)...]).removingPercentEncoding
        }
        switch parts[1] {
        case "prompt":
            guard let directory = fields["cwd"] else { return nil }
            self = .prompt(directory: directory)
        case "start":
            guard let command = fields["cmd"], let directory = fields["cwd"] else { return nil }
            self = .started(command: command, directory: directory)
        case "end":
            guard let code = fields["code"].flatMap({ Int($0) }) else { return nil }
            self = .finished(exitCode: code)
        case "ready":
            self = .ready(text: fields["text"] ?? "")
        case "names":
            self = .names(Set((fields["list"] ?? "").split(separator: " ").map(String.init)), historyFile: fields["history"] ?? "")
        case "history":
            self = .history((fields["list"] ?? "").split(separator: "\n").map(String.init))
        case "files":
            self = .files((fields["list"] ?? "").split(separator: "\n").map(String.init), in: fields["dir"] ?? "")
        case "unsupported":
            self = .unsupported
        default:
            return nil
        }
    }

    /// Bytes que fazem a integração executar `command` exatamente como está.
    public static func submission(of command: String) -> String {
        "\u{1b}[9001~" + encode(command) + ";"
    }

    static func encode(_ text: String) -> String { text.utf8.map { String(format: "%%%02X", $0) }.joined() }
}
