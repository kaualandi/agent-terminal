import Core
import Foundation

/// Histórico do app em JSON por linha, somado ao do zsh, que é só lido.
@MainActor
final class HistoryStore {
    static let shared = HistoryStore()

    private(set) var history = History()
    private let file = URL.applicationSupportDirectory.appending(path: "Agent Terminal/history.jsonl")
    private var isLoaded = false
    private static let limit = 10_000

    func load(shellFile: String) {
        guard !isLoaded else { return }
        isLoaded = true
        let decoder = JSONDecoder()
        var own = ((try? Data(contentsOf: file)) ?? Data()).split(separator: 10).compactMap { try? decoder.decode(HistoryEntry.self, from: $0) }
        if own.count > Self.limit * 2 {
            own = Array(own.suffix(Self.limit))
            write(own.compactMap(encode).reduce(Data(), +), appending: false)
        }
        let shell = (try? Data(contentsOf: URL(filePath: shellFile))).map(History.zsh) ?? []
        history = History(shell.suffix(Self.limit) + own)
    }

    func add(_ entry: HistoryEntry) {
        // Espaço na frente é o jeito do shell de dizer "não guarde isto".
        guard !entry.command.hasPrefix(" "), let line = encode(entry) else { return }
        history.add(entry)
        write(line, appending: true)
    }

    private func encode(_ entry: HistoryEntry) -> Data? { try? JSONEncoder().encode(entry) + [10] }

    /// Só a pessoa pode ler: comandos podem conter segredos.
    private func write(_ data: Data, appending: Bool) {
        let descriptor = open(file.path, O_WRONLY | O_CREAT | (appending ? O_APPEND : O_TRUNC), 0o600)
        guard descriptor >= 0 else { return }
        try? FileHandle(fileDescriptor: descriptor, closeOnDealloc: true).write(contentsOf: data)
    }
}
