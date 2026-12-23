import Core
import Foundation
import Observation

/// A entrada inteligente de um painel: texto, destino e sugestões.
@MainActor @Observable
final class Entry {
    @ObservationIgnored weak var pane: Pane?
    var text = "" { didSet { if text != oldValue { textChanged() } } }
    /// Muda para pedir o foco do teclado.
    var focusRequest = 0
    private(set) var suggestion = ""
    private(set) var completions: [Completion] = []
    private(set) var found: [HistoryEntry]?
    var selection = 0
    private var forced: Destination?
    @ObservationIgnored private var draft = ""
    @ObservationIgnored private var browsing: Int?
    @ObservationIgnored private var recent: [String] = []

    var isSearching: Bool { found != nil }

    /// Um servidor pode não ter o Claude. Aí tudo é comando.
    var canAskAgent: Bool { pane?.remote.map { $0.names.contains("claude") } ?? true }

    var destination: Destination {
        guard canAskAgent else { return .command }
        return forced ?? Destination(for: text, names: pane?.knownNames ?? [], directory: directory)
    }

    private var history: History { pane?.history ?? History() }
    private var directory: String { pane?.remote?.directory ?? pane?.directory ?? "/" }

    private static let completer: Completer = {
        let url = Bundle.main.url(forResource: "completions", withExtension: "json")!
        return Completer(specs: (try? JSONDecoder().decode([String: CommandSpec].self, from: Data(contentsOf: url))) ?? [:])
    }()

    func toggleDestination() {
        guard !isSearching else { return }
        forced = destination == .command ? .agent : .command
        refresh()
    }

    func submit() {
        if let found {
            stopSearch()
            if found.indices.contains(selection) { text = found[selection].command }
            return
        }
        guard !text.allSatisfy(\.isWhitespace), let pane else { return }
        if pane.run(destination == .agent ? Destination.agentCommand(text) : text) { clear() }
    }

    /// Acrescenta ao que já está escrito.
    func insert(_ new: String, forAgent: Bool) {
        if isSearching { stopSearch() }
        text += (text.isEmpty || text.last!.isWhitespace ? "" : " ") + new
        if forAgent { forced = .agent; refresh() }
        focusRequest += 1
    }

    func clear() {
        text = ""
        forced = nil
        browsing = nil
        completions = []
        found = nil
    }

    // MARK: Sugestões

    private func textChanged() {
        if text.isEmpty { forced = nil }
        if isSearching { found = history.search(text); selection = 0; return }
        if let browsing, recent[browsing] == text { completions = []; suggestion = ""; return }
        browsing = nil
        refresh()
    }

    func refresh(explicit: Bool = false) {
        selection = 0
        guard let pane, destination == .command, !text.isEmpty else { completions = []; suggestion = ""; return }
        suggestion = history.suggestion(for: text, in: directory).map { String($0.dropFirst(text.count)) } ?? ""
        completions = Self.completer.completions(for: text, names: pane.knownNames, directory: directory, history: history, remote: pane.remote.map { remote in { remote.files(in: $0) } }, explicit: explicit)
    }

    func acceptSuggestion() -> Bool {
        guard !suggestion.isEmpty, !isSearching else { return false }
        text += suggestion
        return true
    }

    func acceptCompletion() {
        if isSearching { submit(); return }
        if completions.isEmpty { refresh(explicit: true); return }
        text = completions[selection].result
    }

    /// Setas: andam na lista aberta ou, sem lista, pelos comandos anteriores.
    func move(_ step: Int) -> Bool {
        let count = found?.count ?? completions.count
        if count > 0 { selection = min(max(selection + step, 0), count - 1); return true }
        guard !isSearching, !text.contains("\n") || browsing != nil else { return false }
        if browsing == nil {
            guard step < 0 else { return false }
            draft = text
            recent = history.search("", limit: 500).map(\.command)
        }
        let next = (browsing ?? -1) - step
        if next < 0 { browsing = nil; text = draft; completions = []; return true }
        guard recent.indices.contains(next) else { return true }
        browsing = next
        text = recent[next]
        return true
    }

    func startSearch() {
        draft = text
        found = history.search(text)
        selection = 0
        completions = []
        suggestion = ""
        focusRequest += 1
    }

    /// Esc fecha o que estiver aberto, uma coisa por vez.
    func cancel() {
        if isSearching { stopSearch(); text = draft } else { completions = [] }
    }

    private func stopSearch() { found = nil }
}
