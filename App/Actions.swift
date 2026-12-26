import SwiftUI

/// Ações do app. O menu e a paleta de comandos leem daqui, então nome e atalho nunca divergem.
enum Action: CaseIterable, Identifiable {
    case clear, find, toggleDestination, searchHistory, resolve
    case newTab, newSession, openProject, showWaiting
    case splitRight, splitDown, closePane
    case openFile, showChanges, save

    var id: Self { self }

    var group: String {
        switch self {
        case .clear, .find, .toggleDestination, .searchHistory, .resolve: "Terminal"
        case .newTab, .newSession, .openProject, .showWaiting: "Sessões"
        case .splitRight, .splitDown, .closePane: "Painéis"
        case .openFile, .showChanges, .save: "Arquivos"
        }
    }

    var title: String {
        switch self {
        case .clear: "Limpar terminal"
        case .find: "Buscar"
        case .toggleDestination: "Trocar entre Comando e Claude"
        case .searchHistory: "Buscar no histórico"
        case .resolve: "Resolver erro com o Claude"
        case .newTab: "Nova aba"
        case .newSession: "Nova sessão…"
        case .openProject: "Abrir projeto…"
        case .showWaiting: "Ir para quem está aguardando"
        case .splitRight: "Dividir à direita"
        case .splitDown: "Dividir abaixo"
        case .closePane: "Fechar painel"
        case .openFile: "Abrir arquivo…"
        case .showChanges: "Alterações do projeto"
        case .save: "Salvar"
        }
    }

    var symbol: String {
        switch self {
        case .clear: "ink_eraser"
        case .find: "search"
        case .toggleDestination: "swap_horiz"
        case .searchHistory: "history"
        case .resolve: "claude"
        case .newTab: "add"
        case .newSession: "claude"
        case .openProject: "create_new_folder"
        case .showWaiting: "front_hand"
        case .splitRight: "splitscreen_right"
        case .splitDown: "splitscreen_bottom"
        case .closePane: "close"
        case .openFile: "draft"
        case .showChanges: "difference"
        case .save: "save"
        }
    }

    var shortcut: KeyboardShortcut? {
        switch self {
        case .clear: .init("k")
        case .find: .init("f")
        case .toggleDestination: .init("i")
        case .searchHistory: .init("r", modifiers: .control)
        case .resolve: .init("j")
        case .newTab: .init("t")
        case .newSession: .init("n")
        case .openProject: .init("o")
        case .showWaiting: .init("a", modifiers: [.command, .shift])
        case .splitRight: .init("d")
        case .splitDown: .init("d", modifiers: [.command, .shift])
        case .closePane: .init("w")
        case .openFile: .init("p")
        case .showChanges: nil
        case .save: .init("s")
        }
    }

    @MainActor func isEnabled(_ model: AppModel) -> Bool {
        switch self {
        case .newTab, .newSession, .openProject: true
        case .showWaiting: !model.waiting.isEmpty
        case .resolve: model.selected.map { $0.focused.failure != nil && $0.focused.rescue?.isRunning != true } ?? false
        case .searchHistory, .toggleDestination: model.selected?.focused.showsEntry == true
        case .save: model.files.document?.isDirty == true
        case .closePane: model.selected != nil || model.files.focusedDocument != nil
        default: model.selected != nil
        }
    }

    @MainActor func perform(_ model: AppModel) {
        switch self {
        case .clear: model.selected?.focused.clear()
        case .find: if let document = model.files.focusedDocument, document.isEditing { document.editor.find() } else { model.selected?.focused.search = .init() }
        case .toggleDestination: model.selected?.focused.entry.toggleDestination()
        case .searchHistory: model.selected?.focused.entry.startSearch()
        case .resolve: model.selected?.focused.resolve()
        case .newTab: model.newTab()
        case .newSession: model.show(.newSession)
        case .openProject: model.openProject()
        case .showWaiting: model.showWaiting()
        case .splitRight: model.split(.horizontal)
        case .splitDown: model.split(.vertical)
        case .closePane: model.requestClose()
        case .openFile: model.files.showsTree = true; model.files.focusFilter += 1
        case .showChanges: model.files.panel = .changes
        case .save: model.files.document?.save()
        }
    }
}

struct ActionButton: View {
    let action: Action
    let model: AppModel

    var body: some View {
        Button(action.title) { if action != .newSession, model.palette != nil { model.closePalette() }; action.perform(model) }.keyboardShortcut(action.shortcut).disabled(!action.isEnabled(model))
    }
}

extension KeyboardShortcut {
    /// "⇧⌘D", na ordem do macOS.
    var text: String {
        [(EventModifiers.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")].filter { modifiers.contains($0.0) }.map(\.1).joined() + String(key.character).uppercased()
    }
}
