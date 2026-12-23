import SwiftUI
import Terminal

@main
struct AgentTerminalApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    init() {
        // O app restaura o próprio estado. A do macOS, depois de um `kill -9`, reabriria sem janela.
        UserDefaults.standard.register(defaults: ["ApplePersistenceIgnoreState": true, "NSQuitAlwaysKeepsWindows": false])
        // Aspas e traços precisam chegar ao shell como foram digitados.
        for name in ["Quote", "Dash", "Text", "Period"] { UserDefaults.standard.set(false, forKey: "NSAutomatic\(name)SubstitutionEnabled") }
    }

    var body: some Scene {
        Window("Agent Terminal", id: "main") {
            MainWindow().environment(delegate.model)
        }
        .defaultSize(width: 1280, height: 820)
        .restorationBehavior(.disabled)
        .commands { AppCommands(model: delegate.model) }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()

    /// Fechar a janela não encerra os agentes. Ela volta pelo Dock.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        model.confirmQuit() ? .terminateNow : .terminateCancel
    }
}

struct AppCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Nova aba") { model.newTab() }.keyboardShortcut("t")
            Button("Abrir arquivo…") { model.files.showsTree = true; model.files.focusFilter += 1 }.keyboardShortcut("p")
            Button("Alterações do projeto") { model.files.panel = .changes }
            Divider()
            Button("Fechar painel") { model.requestClose() }.keyboardShortcut("w")
        }
        CommandGroup(replacing: .saveItem) {
            Button("Salvar") { model.files.document?.save() }.keyboardShortcut("s").disabled(model.files.document?.isDirty != true)
        }
        CommandGroup(replacing: .textEditing) {
            Button("Buscar") {
                if let document = model.files.focusedDocument { document.editor.find() } else { model.selected?.focused.search = .init() }
            }.keyboardShortcut("f")
        }
        CommandMenu("Terminal") {
            Button("Limpar terminal") { model.selected?.focused.clear() }.keyboardShortcut("k")
            Divider()
            Button("Dividir à direita") { model.split(.horizontal) }.keyboardShortcut("d")
            Button("Dividir abaixo") { model.split(.vertical) }.keyboardShortcut("d", modifiers: [.command, .shift])
        }
        CommandMenu("Entrada") {
            Button("Trocar entre Comando e Claude") { model.selected?.focused.entry.toggleDestination() }.keyboardShortcut("i")
            Button("Buscar no histórico") { model.selected?.focused.entry.startSearch() }.keyboardShortcut("r", modifiers: .control)
                .disabled(model.selected?.focused.showsEntry != true)
        }
        CommandGroup(after: .toolbar) {
            Toggle("Ilha no topo da tela", isOn: Bindable(model.island).isEnabled)
        }
        CommandMenu("Sessões") {
            Button("Ir para quem está aguardando") { model.showWaiting() }.keyboardShortcut("a", modifiers: [.command, .shift])
                .disabled(model.waiting.isEmpty)
            Divider()
            ForEach(1..<10) { position in
                Button("Ir para a sessão \(position)") { model.select(position: position) }
                    .keyboardShortcut(KeyEquivalent(Character("\(position)")))
            }
        }
    }
}
