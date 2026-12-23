import AppKit
import Core
import Terminal

/// Um painel: um shell e o que o app sabe sobre ele.
@MainActor @Observable
final class Pane: Identifiable {
    let id: UUID
    let terminal: TerminalView
    private(set) var directory: String { didSet { repository = Repository(containing: directory) } }
    private(set) var repository: Repository?
    /// Comando em execução, informado pela integração do shell.
    private(set) var command: String?
    private(set) var agent: Agent?
    private(set) var activity = AgentActivity.idle
    private(set) var memory: UInt64 = 0
    /// A entrada aparece quando o shell espera um comando e some quando um programa assume o terminal.
    private(set) var showsEntry = false
    let entry = Entry()
    private var terminalTitle = ""
    var search: Search?

    struct Search: Equatable { var query = ""; var total: Int?; var selected: Int? }

    @ObservationIgnored private let token = UUID().uuidString
    @ObservationIgnored private var isReady = false
    @ObservationIgnored private var started = Date.now
    @ObservationIgnored private var device: dev_t?
    @ObservationIgnored var onFocus: () -> Void = {}
    @ObservationIgnored var onExit: () -> Void = {}

    init(id: UUID = UUID(), directory: String) {
        self.id = id
        let directory = FileManager.default.fileExists(atPath: directory) ? directory : NSHomeDirectory()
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
        repository = Repository(containing: directory)
        terminal.onEvent = { [weak self] in self?.handle($0) }
        terminal.onRedirectInput = { [weak self] in
            guard let self, self.showsEntry else { return false }
            self.entry.focusRequest += 1
            return true
        }
        entry.pane = self
    }

    /// Só o zsh recebe a nossa integração. Outros shells funcionam como terminal comum, sem a faixa da entrada.
    static let hasIntegration = getpwuid(getuid()).map { String(cString: $0.pointee.pw_shell).hasSuffix("/zsh") } ?? false

    /// Executa o comando exato no shell. Devolve `false` se ele ainda está ocupado.
    func run(_ command: String) -> Bool {
        guard isReady else { return false }
        isReady = false
        terminal.send(ShellEvent.submission(of: command))
        return true
    }

    var isRunning: Bool { command != nil || agent != nil }

    var title: String {
        if agent != nil {
            // O Claude anima um símbolo no começo do título; sem ele, a linha não pisca.
            let clean = terminalTitle.drop { !$0.isLetter && !$0.isNumber }
            return clean.isEmpty ? agent!.name : String(clean)
        }
        if let command { return command.components(separatedBy: .newlines)[0] }
        return directory == NSHomeDirectory() ? "Início" : URL(filePath: directory).lastPathComponent
    }

    var project: String {
        repository?.name ?? (directory == NSHomeDirectory() ? "Início" : URL(filePath: directory).lastPathComponent)
    }

    /// ⌘K. Com um programa aberto apaga só o histórico e pede que ele se redesenhe: nunca digita nada nele.
    func clear() {
        terminal.perform("clear_screen")
        if isRunning { terminal.requestRedraw() }
    }

    private func handle(_ event: TerminalEvent) {
        switch event {
        case .title(let title): terminalTitle = title
        case .message(ShellEvent.channel, let body):
            guard let event = ShellEvent(body: body, token: token) else { return }
            switch event {
            case .prompt(let directory):
                command = nil
                setAgent(nil)
                if self.directory != directory || repository != Repository(containing: directory) { self.directory = directory }
            case .started(let command, _):
                self.command = command
                isReady = false
                started = .now
                // Comando rápido não tira a entrada do lugar: o que for digitado enquanto isso já é o próximo.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                    if let self, !self.isReady { self.showsEntry = false }
                }
            case .finished(let code):
                if let command { HistoryStore.shared.add(.init(command: command, date: started, directory: directory, project: project, exitCode: code)) }
                command = nil
            case .ready(let text):
                isReady = true
                showsEntry = true
                if !text.isEmpty { entry.text = text }
            case .names(let names, let file):
                entry.names = names
                HistoryStore.shared.load(shellFile: file)
            }
        case .message(AgentEvent.channel, let body):
            guard let event = AgentEvent(body: body), command != nil else { return }
            if agent == nil { agent = Agent(rawValue: event.agent) }
            // `cd pasta && claude` não passa pelo prompt: só o agente sabe onde está.
            if case .sessionStarted = event.kind, !event.directory.isEmpty, event.directory != directory { directory = event.directory }
            activity.apply(event.kind)
        case .searchTotal(let total): search?.total = total
        case .searchSelected(let index): search?.selected = index
        case .openURL(let text):
            if let url = URL(string: text), ["http", "https", "mailto"].contains(url.scheme) { NSWorkspace.shared.open(url) }
        case .focused: onFocus()
        case .exited: onExit()
        default: break
        }
    }

    private func setAgent(_ new: Agent?) {
        guard agent != new else { return }
        agent = new
        activity = .idle
    }

    /// Terminal deste painel, para achar os processos dele na tabela do sistema.
    var terminalDevice: dev_t? {
        if device == nil, let tty = terminal.tty {
            var info = stat()
            if stat(tty, &info) == 0 { device = info.st_rdev }
        }
        return device
    }

    func update(memory: UInt64, agent: Agent?) {
        if self.memory != memory { self.memory = memory }
        if command != nil { setAgent(agent) }
    }
}
