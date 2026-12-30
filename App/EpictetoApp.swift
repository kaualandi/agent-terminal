import SwiftUI
import Terminal

@main @MainActor
enum Main {
    /// Antes de qualquer cena: o modelo já nasce lendo preferências e sessões salvas.
    static func main() {
        adoptOldData()
        EpictetoApp.main()
    }

    /// O app se chamava Agent Terminal. Na primeira abertura, traz os dados e as preferências dele.
    private static func adoptOldData() {
        let oldID = "dev.kaualandi.agent-terminal", files = FileManager.default
        let old = URL.applicationSupportDirectory.appending(path: "Agent Terminal"), new = URL.applicationSupportDirectory.appending(path: "Epicteto")
        guard files.fileExists(atPath: old.path), !files.fileExists(atPath: new.path) else { return }
        guard NSRunningApplication.runningApplications(withBundleIdentifier: oldID).isEmpty else {
            let alert = NSAlert()
            alert.messageText = "Feche o Agent Terminal primeiro"
            alert.informativeText = "O Epicteto é o novo nome dele e vai trazer suas sessões, seu histórico e suas preferências. Depois de fechar, abra o Epicteto de novo."
            alert.runModal()
            exit(0)
        }
        do { try files.moveItem(at: old, to: new) } catch {
            NSAlert(error: error).runModal()
            exit(1)
        }
        for (key, value) in UserDefaults.standard.persistentDomain(forName: oldID) ?? [:] { UserDefaults.standard.set(value, forKey: key) }
    }
}

struct EpictetoApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    init() {
        // O app restaura o próprio estado. A do macOS, depois de um `kill -9`, reabriria sem janela.
        UserDefaults.standard.register(defaults: ["ApplePersistenceIgnoreState": true, "NSQuitAlwaysKeepsWindows": false])
        // Aspas e traços precisam chegar ao shell como foram digitados.
        for name in ["Quote", "Dash", "Text", "Period"] { UserDefaults.standard.set(false, forKey: "NSAutomatic\(name)SubstitutionEnabled") }
    }

    var body: some Scene {
        Window("Epicteto", id: "main") {
            MainWindow().environment(delegate.model)
        }
        .defaultSize(width: 1280, height: 820)
        .restorationBehavior(.disabled)
        .commands { AppCommands(model: delegate.model) }
        Settings { SettingsView(model: delegate.model) }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    private var statusItem: StatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = StatusItem(model: model)
        model.capsLight.follow { [model] in !model.waiting.isEmpty ? .waiting : model.working.isEmpty ? .off : .working }
    }

    func applicationWillTerminate(_ notification: Notification) { model.capsLight.restore() }

    /// Fechar a janela não encerra os agentes. Ela volta pelo Dock.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationDidBecomeActive(_ notification: Notification) { model.becameActive() }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        model.confirmQuit() ? .terminateNow : .terminateCancel
    }
}

struct AppCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            button(.newTab)
            button(.newSession)
            button(.openProject)
            button(.openFile)
            button(.showChanges)
            Divider()
            button(.closePane)
        }
        CommandGroup(replacing: .saveItem) { button(.save) }
        CommandGroup(replacing: .textEditing) { button(.find) }
        CommandMenu("Terminal") {
            button(.clear)
            Divider()
            button(.splitRight)
            button(.splitDown)
        }
        CommandMenu("Entrada") {
            button(.toggleDestination)
            button(.searchHistory)
            button(.resolve)
        }
        CommandGroup(after: .toolbar) {
            Button("Paleta de comandos") { model.show(.commands) }.keyboardShortcut("p", modifiers: [.command, .shift])
            Toggle("Ilha no topo da tela", isOn: Bindable(model.island).isEnabled)
        }
        CommandMenu("Sessões") {
            button(.showWaiting)
            Divider()
            ForEach(1..<10) { position in
                Button("Ir para a sessão \(position)") { model.select(position: position) }
                    .keyboardShortcut(KeyEquivalent(Character("\(position)")))
            }
        }
    }
    private func button(_ action: Action) -> some View { ActionButton(action: action, model: model) }
}
