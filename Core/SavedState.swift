import CoreGraphics
import Foundation

/// O que volta ao reabrir o app. Agentes não entram: o painel volta como shell na mesma pasta.
public struct SavedState: Codable, Equatable, Sendable {
    public struct Pane: Codable, Equatable, Sendable {
        public var id: UUID
        public var directory: String
        public init(id: UUID, directory: String) { (self.id, self.directory) = (id, directory) }
    }

    public struct Session: Codable, Equatable, Sendable {
        public var id: UUID
        public var layout: PaneLayout
        public var panes: [Pane]
        public var focused: UUID
        public init(id: UUID, layout: PaneLayout, panes: [Pane], focused: UUID) {
            (self.id, self.layout, self.panes, self.focused) = (id, layout, panes, focused)
        }

        /// Arquivo editado à mão não pode deixar painel sem pasta nem foco perdido.
        var isValid: Bool {
            let ids = layout.panes
            return Set(ids).count == ids.count && ids.count == panes.count && Set(ids) == Set(panes.map(\.id)) && ids.contains(focused)
        }
    }

    public var window: CGRect?
    public var sessions: [Session]
    public var selected: UUID?
    public var files: Files?
    /// Projetos usados, do mais recente ao mais antigo.
    public var recents: [String]?

    public struct Files: Codable, Equatable, Sendable {
        public var open: [String]
        public var selected: String?
        public var expanded: [String]
        public init(open: [String] = [], selected: String? = nil, expanded: [String] = []) {
            (self.open, self.selected, self.expanded) = (open, selected, expanded)
        }
    }

    public init(window: CGRect? = nil, sessions: [Session] = [], selected: UUID? = nil, files: Files? = nil, recents: [String]? = nil) {
        (self.window, self.sessions, self.selected, self.files, self.recents) = (window, sessions, selected, files, recents)
    }

    public static func load(from file: URL) -> SavedState {
        guard let data = try? Data(contentsOf: file), var state = try? JSONDecoder().decode(SavedState.self, from: data) else { return SavedState() }
        state.sessions.removeAll { !$0.isValid }
        return state
    }

    public func save(to file: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: file, options: .atomic)
    }
}
