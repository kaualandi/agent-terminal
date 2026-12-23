import Core
import Foundation

/// Um item da sidebar: um ou mais painéis divididos na mesma área.
@MainActor @Observable
final class Session: Identifiable {
    let id: UUID
    var layout: PaneLayout
    private(set) var panes: [UUID: Pane]
    var focusedID: UUID

    init(id: UUID = UUID(), pane: Pane) {
        self.id = id
        layout = .pane(pane.id)
        panes = [pane.id: pane]
        focusedID = pane.id
    }

    init(restoring saved: SavedState.Session) {
        id = saved.id
        layout = saved.layout
        panes = Dictionary(uniqueKeysWithValues: saved.panes.map { ($0.id, Pane(id: $0.id, directory: $0.directory)) })
        focusedID = saved.focused
    }

    var focused: Pane { panes[focusedID]! }
    var orderedPanes: [Pane] { layout.panes.compactMap { panes[$0] } }

    var saved: SavedState.Session {
        .init(id: id, layout: layout, panes: orderedPanes.map { .init(id: $0.id, directory: $0.directory) }, focused: focusedID)
    }

    func split(_ axis: PaneLayout.Axis) -> Pane {
        let pane = Pane(directory: focused.directory)
        layout = layout.splitting(focusedID, axis: axis, adding: pane.id)
        panes[pane.id] = pane
        focusedID = pane.id
        return pane
    }

    /// Devolve `false` quando era o último painel e a sessão deve sair.
    func remove(_ pane: Pane) -> Bool {
        let order = layout.panes
        guard let remaining = layout.removing(pane.id) else { return false }
        if focusedID == pane.id, let index = order.firstIndex(of: pane.id) { focusedID = order[index == 0 ? 1 : index - 1] }
        layout = remaining
        panes[pane.id] = nil
        return true
    }
}
