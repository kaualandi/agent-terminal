import AppKit
import Core
import Observation
import SwiftUI
import Terminal

@MainActor @Observable
final class AppModel {
    private(set) var sessions: [Session] = []
    var selectedID: UUID?
    var windowFrame: CGRect?
    enum Palette { case commands, newSession }
    private(set) var palette: Palette?
    private var recents: [String]
    /// Minutos parado até o Claude ser congelado. Zero nunca congela.
    var freezeAfter = UserDefaults.standard.object(forKey: "freezeAfter") as? Int ?? 30 {
        didSet { UserDefaults.standard.set(freezeAfter, forKey: "freezeAfter") }
    }

    struct Project: Identifiable {
        let name: String, isServer: Bool
        var panes: [Pane]
        var id: String { (isServer ? "ssh:" : "") + name }
    }

    let caffeine = CaffeineControl()
    let capsLight = CapsLight()
    let files: Files
    @ObservationIgnored private(set) lazy var island = Island(model: self)
    @ObservationIgnored private let stateFile: URL
    @ObservationIgnored private var monitor: Task<Void, Never>?

    init() {
        let folder = URL.applicationSupportDirectory.appending(path: "Epicteto")
        stateFile = folder.appending(path: "state.json")
        let saved = SavedState.load(from: stateFile)
        files = Files(restoring: saved.files)
        recents = saved.recents ?? []
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try TerminalRuntime.shared.start(configFile: Self.configuration(in: folder))
        } catch {
            NSAlert(error: error).runModal()
            exit(1)
        }
        TerminalRuntime.shared.confirmPaste = { text in
            confirm("Colar este texto?", "Ele tem quebras de linha e pode executar comandos assim que for colado:\n\n\(text.prefix(400))", action: "Colar")
        }
        windowFrame = saved.window
        sessions = saved.sessions.map(Session.init(restoring:))
        panes.forEach(connect)
        selectedID = sessions.contains { $0.id == saved.selected } ? saved.selected : sessions.first?.id
        save()
        Preferences.shared.onChange = { if let file = try? Self.configuration(in: folder) { TerminalRuntime.shared.reload(configFile: file) } }
        island.start()
        Notifier.shared.start { [weak self] in self?.reveal($0) }
        monitor = Task { [weak self] in
            while !Task.isCancelled {
                await self?.measure()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    var selected: Session? { sessions.first { $0.id == selectedID } }

    var panes: [Pane] { sessions.flatMap(\.orderedPanes) }

    /// Painéis agrupados por projeto ou servidor, na ordem em que cada um apareceu.
    var projects: [Project] {
        var groups: [Project] = []
        for pane in panes {
            let own = Project(name: pane.project, isServer: pane.remote != nil, panes: [pane])
            if let index = groups.firstIndex(where: { $0.id == own.id }) { groups[index].panes.append(pane) } else { groups.append(own) }
        }
        return groups
    }

    /// Painel em foco. Escolher outro na sidebar leva à aba onde ele está.
    var focusedPane: UUID? {
        get { selected?.focusedID }
        set {
            guard let newValue, let session = sessions.first(where: { $0.panes[newValue] != nil }) else { return }
            session.focusedID = newValue
            selectedID = session.id
            Notifier.shared.remove(newValue)
            island.releaseWatched()
        }
    }

    /// A pessoa está com esta sessão na frente.
    func isWatching(_ pane: Pane) -> Bool { NSApp.isActive && focusedPane == pane.id }

    // MARK: Ações

    func newTab() { newTab(in: selected?.focused.directory ?? NSHomeDirectory()) }

    @discardableResult
    func newTab(in directory: String) -> Pane {
        let pane = Pane(directory: directory)
        connect(pane)
        let session = Session(pane: pane)
        let index = sessions.firstIndex { $0.id == selectedID }.map { $0 + 1 } ?? sessions.endIndex
        sessions.insert(session, at: index)
        selectedID = session.id
        return pane
    }

    func newSession(agent: Agent?, task: String, directory: String) {
        remember(directory)
        let pane = newTab(in: directory)
        // No shell, o texto fica na entrada: quem decide rodar é a pessoa.
        if let agent { pane.firstCommand = Destination.agentCommand(task, agent: agent) } else { pane.entry.text = task }
    }

    /// Leva a conversa do segundo plano para o terminal. As duas não podem escrever nela ao mesmo tempo.
    func open(_ rescue: RescueSession) {
        rescue.stop()
        newTab(in: rescue.directory).firstCommand = "claude --resume \(rescue.id.uuidString.lowercased())"
    }

    func openProject() {
        guard let folder = Self.chooseFolder() else { return }
        open(project: folder)
    }

    func open(project folder: String) {
        remember(folder)
        newTab(in: folder)
        showWindow()
    }

    static func chooseFolder() -> String? {
        let panel = NSOpenPanel()
        (panel.canChooseDirectories, panel.canChooseFiles, panel.prompt) = (true, false, "Abrir")
        return panel.runModal() == .OK ? panel.url?.path : nil
    }

    // MARK: Projetos recentes

    var recentProjects: [String] { recents.filter { FileManager.default.fileExists(atPath: $0) } }

    func remember(_ directory: String) {
        let project = URL(filePath: Repository(containing: directory)?.project ?? directory).resolvingSymlinksInPath().path
        guard recents.first != project else { return }
        recents = Array(([project] + recents.filter { $0 != project }).prefix(20))
    }

    // MARK: Paletas

    func show(_ palette: Palette) {
        showWindow()
        self.palette = self.palette == palette ? nil : palette
        if self.palette == nil { focusTerminal() }
    }

    func closePalette() {
        palette = nil
        focusTerminal()
    }

    func split(_ axis: PaneLayout.Axis) {
        guard let selected else { return }
        connect(selected.split(axis))
    }

    func select(position: Int) {
        let visible = projects.flatMap(\.panes)
        guard visible.indices.contains(position - 1) else { return }
        focusedPane = visible[position - 1].id
        focusTerminal()
    }

    /// Quem espera há mais tempo primeiro.
    var waiting: [Pane] { panes.filter { $0.waitingSince != nil }.sorted { $0.waitingSince! < $1.waitingSince! } }
    var working: [Pane] { panes.filter { $0.activity == .working } }

    /// ⌘⇧A. Repetir passa para o próximo da fila.
    func showWaiting() {
        let queue = waiting
        guard !queue.isEmpty else { return }
        let current = queue.firstIndex { $0.id == focusedPane }
        reveal(queue[current.map { ($0 + 1) % queue.count } ?? 0].id)
    }

    @ObservationIgnored private var isRevealing = false

    func reveal(_ pane: UUID) {
        focusedPane = pane
        showApp()
    }

    func showApp() {
        isRevealing = !NSApp.isActive
        NSApp.activate()
        showWindow()
        focusTerminal()
    }

    /// Em tela cheia a janela fica em outro Space, e o macOS só vai até lá se o app já estiver ativo.
    func becameActive() {
        guard isRevealing else { return }
        isRevealing = false
        showWindow()
        if palette == nil { focusTerminal() }
    }

    private func showWindow() {
        // Fechada, a janela só é recriada pelo mesmo caminho do clique no Dock.
        if let window = NSApp.windows.first(where: { $0.identifier?.rawValue.hasPrefix("main") == true }) { window.makeKeyAndOrderFront(nil) }
    }

    func requestClose() {
        if let document = files.focusedDocument {
            files.close(document)
            if files.document == nil { focusTerminal() }
            return
        }
        guard let pane = selected?.focused else { return }
        if pane.isRunning || pane.rescue?.isRunning == true, !confirm("Fechar “\(pane.title)”?", "Há um processo rodando neste painel. Ele será encerrado.", action: "Fechar") { return }
        close(pane)
    }

    // MARK: Conversa com o agente

    var canSendToAgent: Bool { selected.map { $0.focused.showsEntry || $0.focused.agent != nil } ?? false }

    func sendToAgent(_ text: String) { selected?.focused.insert(text, forAgent: true) }

    func focusTerminal() {
        guard let pane = selected?.focused else { return }
        if pane.showsEntry { pane.entry.focusRequest += 1 } else if pane.frozen == nil { pane.terminal.window?.makeFirstResponder(pane.terminal) }
    }

    /// Agente que está trabalhando no projeto do visualizador, o provável autor de uma mudança no disco.
    var workingAgent: String? { panes.first { $0.agent != nil && ($0.repository?.root ?? $0.directory) == files.root }?.kind }

    func confirmQuit() -> Bool {
        let unsaved = files.documents.filter(\.isDirty).map { "• \($0.name)" }
        if !unsaved.isEmpty, !confirm("Encerrar sem salvar?", "As mudanças nestes arquivos serão perdidas:\n\n\(unsaved.joined(separator: "\n"))", action: "Encerrar") { return false }
        let working = panes.filter(\.status.isBusy)
        guard !working.isEmpty else { return true }
        let names = working.map { "• \($0.title)" }.joined(separator: "\n")
        return confirm("Encerrar com agentes trabalhando?", "Estas sessões serão interrompidas:\n\n\(names)", action: "Encerrar")
    }

    private func close(_ pane: Pane) {
        guard let index = sessions.firstIndex(where: { $0.panes[pane.id] != nil }) else { return }
        let session = sessions[index]
        if !session.remove(pane) {
            sessions.remove(at: index)
            if selectedID == session.id { selectedID = sessions.isEmpty ? nil : sessions[min(index, sessions.count - 1)].id }
        }
        Notifier.shared.remove(pane.id)
        pane.closeRescue()
        pane.terminal.removeFromSuperview()
        pane.terminal.close()
    }

    private func connect(_ pane: Pane) {
        pane.onActivity = { [weak self, weak pane] in
            guard let self, let pane else { return }
            self.island.update(pane)
            if case .needsYou = pane.activity { AccessibilityNotification.Announcement("\(pane.title): \(pane.status.text)").post() }
            // Com a ilha ligada, ela já avisa.
            Notifier.shared.update(pane, isWatching: self.isWatching(pane) || self.island.isEnabled)
        }
        pane.onExit = { [weak self, weak pane] in if let pane { self?.close(pane) } }
        pane.onFocus = { [weak self, weak pane] in
            guard let pane, let session = self?.sessions.first(where: { $0.panes[pane.id] != nil }) else { return }
            if session.focusedID != pane.id { session.focusedID = pane.id }
            self?.island.releaseWatched()
        }
    }

    // MARK: Persistência

    /// Grava agora e de novo a cada mudança em qualquer dado lido aqui. Sobrevive a `kill -9`.
    private func save() {
        let state = withObservationTracking {
            SavedState(window: windowFrame, sessions: sessions.map(\.saved), selected: selectedID, files: files.saved, recents: recents)
        } onChange: { [weak self] in
            DispatchQueue.main.async { self?.save() }
        }
        do { try state.save(to: stateFile) } catch { NSLog("estado não salvo: %@", "\(error)") }
    }

    /// O Ghostty lê a configuração de um arquivo, e os temas precisam de caminho absoluto.
    private static func configuration(in folder: URL) throws -> URL {
        let resources = Bundle.main.resourceURL!
        let base = try String(contentsOf: resources.appending(path: "ghostty.conf"), encoding: .utf8)
        let themes = resources.appending(path: "themes").path
        let file = folder.appending(path: "ghostty.conf")
        let features = Preferences.shared.ligatures ? "" : "font-feature = -calt\nfont-feature = -liga\n"
        try (base + features + "theme = light:\(themes)/light,dark:\(themes)/dark\n").write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    // MARK: Processos

    private func measure() async {
        let panes = panes
        let devices = panes.map { ($0.terminalDevice, $0.terminal.tty ?? "") }
        let measured = await Task.detached(priority: .utility) {
            let table = ProcessTable.current()
            return devices.map { device, tty -> (UInt64, Agent?, RemoteShell.Connection?) in
                guard let device else { return (0, nil, nil) }
                let processes = table.processes(on: device)
                return (processes.reduce(0) { $0 + ProcessTable.memory(of: $1) }, processes.lazy.compactMap { Agent(executable: ProcessTable.path(of: $0)) }.first,
                        table.server(on: device, tty: tty))
            }
        }.value
        for (pane, (memory, agent, server)) in zip(panes, measured) { pane.update(memory: memory, agent: agent, server: server) }
        freezeIdle()
        caffeine.update(self.panes.map { .init(isWorking: $0.activity == .working, lastOutput: $0.rescue?.isRunning == true ? .now : $0.lastOutput, stoppedAt: $0.stoppedAt) })
    }

    /// Congela o Claude parado há `freezeAfter` minutos, contados da última escrita no terminal, que um rascunho também atualiza.
    /// Nunca o da aba que a pessoa está vendo.
    private func freezeIdle() {
        guard freezeAfter > 0 else { return }
        let limit = Date.now.addingTimeInterval(-Double(freezeAfter * 60))
        for pane in panes where pane.canFreeze && max(pane.stoppedAt ?? .distantPast, pane.lastOutput) < limit {
            if NSApp.isActive, selected?.panes[pane.id] != nil { continue }
            pane.freeze()
        }
    }
}

@MainActor func confirm(_ title: String, _ message: String, action: String) -> Bool {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = message
    alert.alertStyle = .warning
    alert.addButton(withTitle: action)
    alert.addButton(withTitle: "Cancelar").keyEquivalent = "\u{1b}"
    return alert.runModal() == .alertFirstButtonReturn
}
