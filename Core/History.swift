import Foundation

public struct HistoryEntry: Codable, Equatable, Sendable {
    public var command: String
    public var date: Date
    public var directory: String?
    public var project: String?
    public var exitCode: Int?

    public init(command: String, date: Date, directory: String? = nil, project: String? = nil, exitCode: Int? = nil) {
        (self.command, self.date, self.directory, self.project, self.exitCode) = (command, date, directory, project, exitCode)
    }
}

extension String {
    /// Compara bytes. `hasPrefix` normaliza Unicode e, com milhares de comandos, atrasa cada tecla.
    func begins(with prefix: String) -> Bool { utf8.starts(with: prefix.utf8) }
}

/// Histórico em ordem cronológica, com o que veio do zsh e o que rodou no app.
public struct History: Sendable {
    public private(set) var entries: [HistoryEntry]

    public init(_ entries: [HistoryEntry] = []) { self.entries = entries.sorted { $0.date < $1.date } }

    public mutating func add(_ entry: HistoryEntry) { entries.append(entry) }

    /// Completa o texto com o comando mais recente que começa igual, de preferência usado nesta pasta.
    public func suggestion(for text: String, in directory: String) -> String? {
        guard !text.isEmpty else { return nil }
        var fallback: String?
        for entry in entries.reversed() where entry.command.utf8.count > text.utf8.count && entry.command.begins(with: text) && !entry.command.utf8.contains(10) {
            if entry.directory == directory { return entry.command }
            if fallback == nil { fallback = entry.command }
        }
        return fallback
    }

    /// Busca do ⌃R: mais recentes primeiro, sem repetir comando.
    public func search(_ query: String, limit: Int = 50) -> [HistoryEntry] {
        var seen = Set<String>(), found: [HistoryEntry] = []
        for entry in entries.reversed() where query.isEmpty || entry.command.localizedCaseInsensitiveContains(query) {
            if seen.insert(entry.command).inserted { found.append(entry) }
            if found.count == limit { break }
        }
        return found
    }

    /// Lê o arquivo do zsh, simples ou estendido (`: data:duração;comando`), com comandos de várias linhas.
    public static func zsh(_ data: Data) -> [HistoryEntry] {
        // O zsh grava bytes especiais como 0x83 seguido do byte com o bit 32 invertido.
        var bytes: [UInt8] = [], escaped = false
        for byte in data {
            if escaped { bytes.append(byte ^ 32); escaped = false } else if byte == 0x83 { escaped = true } else { bytes.append(byte) }
        }
        var entries: [HistoryEntry] = [], pending = ""
        for line in String(decoding: bytes, as: UTF8.self).split(separator: "\n", omittingEmptySubsequences: false) {
            if line.hasSuffix("\\") { pending += line.dropLast() + "\n"; continue }
            let full = pending + line
            pending = ""
            if let match = full.wholeMatch(of: /: (\d+):\d+;((?s).*)/) {
                entries.append(HistoryEntry(command: String(match.2), date: Date(timeIntervalSince1970: Double(match.1) ?? 0)))
            } else if !full.isEmpty {
                entries.append(HistoryEntry(command: full, date: .distantPast))
            }
        }
        return entries
    }
}
