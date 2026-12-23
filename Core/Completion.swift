import Foundation

public struct Completion: Equatable, Sendable {
    public enum Kind: Sendable { case command, subcommand, option, file, folder, branch }
    public let kind: Kind
    public let name: String
    public let detail: String
    /// Texto da entrada depois de aceitar.
    public let result: String
}

/// Subcomandos e opções descritos em `Resources/completions.json`.
public struct CommandSpec: Decodable, Sendable {
    public var subcommands: [String: String]?
    /// Opções por subcomando. A chave vazia vale para o comando inteiro.
    public var options: [String: [String: String]]?
}

public struct Completer: Sendable {
    public var specs: [String: CommandSpec]
    public init(specs: [String: CommandSpec]) { self.specs = specs }

    private static let branchCommands: Set = ["checkout", "switch", "merge", "rebase", "branch", "cherry-pick", "diff", "log", "push", "pull"]

    /// `remote` lista uma pasta do servidor, com `/` no fim das pastas. Sem ele, vale o disco deste Mac.
    /// `explicit` é o Tab com a palavra vazia: aí vale listar tudo o que cabe na posição.
    public func completions(for text: String, names: Set<String>, directory: String, history: History, remote: ((String) -> [String])? = nil, explicit: Bool = false, limit: Int = 8) -> [Completion] {
        // Só o último comando da linha interessa: `cd x && git ch`.
        let start = text.ranges(of: /\|\||&&|[|;\n]/).last?.upperBound ?? text.startIndex
        let words = Self.words(text[start...])
        guard let word = words.last, explicit || !word.isEmpty else { return [] }
        let head = String(text.dropLast(Self.rawLength(of: text[start...])))
        let previous = words.dropLast().filter { !$0.isEmpty }
        func make(_ kind: Completion.Kind, _ name: String, _ detail: String, _ insertion: String? = nil) -> Completion {
            Completion(kind: kind, name: name, detail: detail, result: head + (insertion ?? name + " "))
        }
        func matching(_ options: [String: String], _ kind: Completion.Kind) -> [Completion] {
            options.filter { $0.key.hasPrefix(word) && $0.key != word }.sorted { $0.key < $1.key }.map { make(kind, $0.key, $0.value) }
        }

        guard let command = previous.first else {
            if word.contains("/") || word.hasPrefix("~") { return Array(files(word, in: directory, remote: remote, foldersOnly: false, make).prefix(limit)) }
            guard !word.isEmpty else { return [] }
            let known = names.filter { $0.hasPrefix(word) && $0 != word }.sorted { ($0.count, $0) < ($1.count, $1) }
            return known.prefix(limit).map { make(.command, $0, specs[$0] == nil ? "" : "Comando") }
        }
        let spec = specs[command], prefix = command + " "
        if word.hasPrefix("-") {
            let sub = previous.dropFirst().first ?? ""
            var options = spec?.options?[""] ?? [:]
            options.merge(spec?.options?[sub] ?? [:]) { $1 }
            // Comando sem descrição: vale o que a pessoa já usou com ele.
            for entry in history.entries.suffix(5000) where entry.command.begins(with: prefix) {
                for used in entry.command.split(whereSeparator: \.isWhitespace) where used.hasPrefix("-") && used.count > 1 {
                    let name = String(used.prefix { $0 != "=" })
                    if options[name] == nil { options[name] = "Usada antes" }
                }
            }
            return Array(matching(options, .option).prefix(limit))
        }
        var found: [Completion] = []
        if previous.count == 1, let subcommands = spec?.subcommands {
            let uses = Dictionary(history.entries.compactMap { $0.command.begins(with: prefix) ? ($0.command.split(separator: " ").dropFirst().first ?? "", 1) : nil }, uniquingKeysWith: +)
            // Os mais usados primeiro. A ordenação é estável, então o empate segue alfabético.
            found += matching(subcommands, .subcommand).sorted { uses[$0.name[...], default: 0] > uses[$1.name[...], default: 0] }
        }
        if command == "git", remote == nil, previous.count > 1, Self.branchCommands.contains(previous[1]) {
            found += (Repository(containing: directory)?.branches ?? []).filter { $0.hasPrefix(word) && $0 != word }.map { make(.branch, $0, "Branch") }
        }
        if previous.count > 1 || spec?.subcommands == nil { found += files(word, in: directory, remote: remote, foldersOnly: command == "cd", make) }
        return Array(found.prefix(limit))
    }

    private func files(_ word: String, in directory: String, remote: ((String) -> [String])?, foldersOnly: Bool, _ make: (Completion.Kind, String, String, String?) -> Completion) -> [Completion] {
        let cut = word.lastIndex(of: "/").map { word.index(after: $0) } ?? word.startIndex
        let folder = String(word[..<cut]), prefix = word[cut...]
        let expanded = (folder as NSString).expandingTildeInPath
        let path = folder.isEmpty ? directory : expanded.hasPrefix("/") ? expanded : directory + "/" + expanded
        let names = remote?(folder.isEmpty ? "." : folder).map { Destination.printable($0) } ?? (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? []
        return names.filter { $0.range(of: prefix, options: [.anchored, .caseInsensitive]) != nil || prefix.isEmpty }
            .filter { prefix.hasPrefix(".") || !$0.hasPrefix(".") }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            .compactMap { entry in
                var isFolder = ObjCBool(remote != nil && entry.hasSuffix("/"))
                let name = isFolder.boolValue ? String(entry.dropLast()) : entry
                if remote == nil { FileManager.default.fileExists(atPath: path + "/" + name, isDirectory: &isFolder) }
                if foldersOnly, !isFolder.boolValue { return nil }
                return make(isFolder.boolValue ? .folder : .file, name, isFolder.boolValue ? "Pasta" : "Arquivo", Self.escape(folder + name) + (isFolder.boolValue ? "/" : " "))
            }
    }

    static func escape(_ path: String) -> String {
        path.replacing(/[^\p{L}\p{N}\/._~+,:@%=-]/) { "\\" + $0.output }
    }

    /// Separa por espaços e desfaz `\ `. A última palavra pode ser vazia, quando o texto termina em espaço.
    static func words(_ text: Substring) -> [String] {
        var words = [""], escaped = false
        for character in text {
            if escaped { words[words.count - 1].append(character); escaped = false }
            else if character == "\\" { escaped = true }
            else if character.isWhitespace { if words.last != "" { words.append("") } }
            else { words[words.count - 1].append(character) }
        }
        return words
    }

    /// Tamanho da última palavra como foi digitada, com as barras de escape.
    static func rawLength(of text: Substring) -> Int {
        var length = 0, escaped = false
        for character in text {
            if escaped { length += 1; escaped = false }
            else if character.isWhitespace { length = 0 }
            else { length += 1; escaped = character == "\\" }
        }
        return length
    }
}
