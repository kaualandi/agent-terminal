import Foundation

/// Para onde vai o texto da entrada: o shell ou o agente.
public enum Destination: Equatable, Sendable {
    case command, agent

    /// Regra do README: a primeira palavra decide, com exceção para erro de digitação.
    public init(for text: String, names: Set<String>, directory: String) {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard let word = words.first(where: { !Self.isAssignment($0) }) else { self = .command; return }
        // `clear; ls` também começa por um comando.
        let first = String(word.prefix { !";|&".contains($0) })
        // Sem a lista do shell não há como saber: o comando é o destino que não surpreende.
        if names.isEmpty || words.count == 1 || names.contains(first) || Self.isPath(first, in: directory) || Self.hasShellSyntax(words) {
            self = .command
        } else {
            self = .agent
        }
    }

    private static func isAssignment(_ word: String) -> Bool { word.contains(/^[A-Za-z_][A-Za-z0-9_]*=/) }

    private static func isPath(_ word: String, in directory: String) -> Bool {
        guard word.contains("/") || word == "~" || word == ".." || word == "." else { return false }
        if word.contains(/^(\.{1,2}|~)?\//) || word.allSatisfy({ $0 == "." }) || word == "~" { return true }
        return FileManager.default.fileExists(atPath: directory + "/" + word)
    }

    private static func hasShellSyntax(_ words: [String]) -> Bool {
        words.contains { word in
            word.contains(/^-{1,2}[A-Za-z]/) || word.contains("|") || word.contains("&&") || word.contains("$(") || word.contains(/^[0-9&]?[<>]/)
        } || words[0].contains(/^[({\\'"]/) && words.last!.contains(/[)}]$/)
    }

    /// Argumento único para o shell. Entre aspas simples, só a própria aspa simples é especial.
    public static func quote(_ text: String) -> String {
        "'" + text.replacing("'", with: "'\\''") + "'"
    }

    /// Comando que abre o agente interativo com o texto exato. O `--` evita que um texto com hífen vire opção.
    public static func agentCommand(_ text: String, agent: Agent = .claude) -> String {
        text.isEmpty ? agent.rawValue : agent.rawValue + (text.hasPrefix("-") ? " -- " : " ") + quote(text)
    }

    /// Texto que veio de arquivo ou nome de arquivo, sem caracteres de controle que o terminal interpretaria.
    public static func printable(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.filter { $0 == "\n" || $0 == "\t" || $0.properties.generalCategory != .control }))
    }
}
