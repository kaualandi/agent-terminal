import AppKit
import Core
import Terminal

@MainActor @Observable
final class AppModel {
    private(set) var tabs: [Tab] = []
    var selection: UUID?

    init() {
        let resources = Bundle.main.resourceURL!
        do {
            try TerminalRuntime.shared.start(configFile: Self.configuration(resources))
            newTab()
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    var current: Tab? { tabs.first { $0.id == selection } }

    func newTab() {
        let tab = Tab(directory: current?.directory ?? NSHomeDirectory())
        tab.terminal.onEvent = { [weak self, weak tab] event in
            if case .exited = event, let tab { self?.close(tab) } else { tab?.handle(event) }
        }
        tabs.append(tab)
        selection = tab.id
    }

    func closeTab() {
        if let current { close(current) }
    }

    private func close(_ tab: Tab) {
        guard let index = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        tabs.remove(at: index)
        if selection == tab.id { selection = tabs.indices.contains(index) ? tabs[index].id : tabs.last?.id }
        tab.terminal.removeFromSuperview()
        tab.terminal.close()
    }

    /// O Ghostty lê a configuração de um arquivo; os temas precisam de caminho absoluto.
    private static func configuration(_ resources: URL) throws -> URL {
        let folder = URL.applicationSupportDirectory.appending(path: "Agent Terminal")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let themes = resources.appending(path: "themes").path
        let base = try String(contentsOf: resources.appending(path: "ghostty.conf"), encoding: .utf8)
        let file = folder.appending(path: "ghostty.conf")
        try (base + "theme = light:\(themes)/light,dark:\(themes)/dark\n").write(to: file, atomically: true, encoding: .utf8)
        return file
    }
}

@MainActor @Observable
final class Tab: Identifiable {
    let id = UUID()
    let terminal: TerminalView
    private let token = UUID().uuidString
    private(set) var title = "zsh"
    private(set) var directory: String
    private(set) var log: [String] = []
    @ObservationIgnored private var started: ContinuousClock.Instant?

    init(directory: String) {
        self.directory = directory
        let shell = Bundle.main.resourceURL!.appending(path: "shell").path
        var environment = [
            "ZDOTDIR": shell + "/zsh",
            "AGENT_TERMINAL_SHELL": shell,
            "AGENT_TERMINAL_TOKEN": token,
            "WARP_CLI_AGENT_PROTOCOL_VERSION": "1",
            "WARP_CLIENT_VERSION": "agent-terminal-\(Bundle.main.infoDictionary!["CFBundleShortVersionString"]!)",
        ]
        environment["AGENT_TERMINAL_ZDOTDIR"] = ProcessInfo.processInfo.environment["ZDOTDIR"]
        terminal = TerminalView(directory: directory, environment: environment)
    }

    func handle(_ event: TerminalEvent) {
        switch event {
        case .title(let title): self.title = title
        case .directory(let directory): self.directory = directory
        case .message(ShellEvent.channel, let body):
            guard let event = ShellEvent(body: body, token: token) else { return }
            switch event {
            case .started: started = .now; append("shell: \(event)")
            case .finished: append("shell: \(event), \(started.map { ContinuousClock.now - $0 } ?? .zero)")
            case .prompt: append("shell: \(event)")
            }
        case .message(AgentEvent.channel, let body):
            append("agente: " + (AgentEvent(body: body).map { "\($0.agent) \($0.kind)" } ?? "inválido (\(body.utf8.count) bytes)"))
        default: break
        }
    }

    private func append(_ line: String) {
        log.append(line)
        if log.count > 200 { log.removeFirst() }
    }
}
