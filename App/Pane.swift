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
    private(set) var activity = AgentActivity.idle {
        didSet {
            guard activity != oldValue else { return }
            if oldValue == .working { stoppedAt = .now }
            waitingSince = if case .needsYou = activity { waitingSince ?? .now } else { nil }
            onActivity()
        }
    }
    private(set) var waitingSince: Date?
    /// Quando o agente parou de trabalhar pela última vez.
    private(set) var stoppedAt: Date?
    /// Primeira linha da última resposta do agente.
    private(set) var lastResponse = ""
    private(set) var memory: UInt64 = 0
    /// A entrada aparece quando o shell espera um comando e some quando um programa assume o terminal.
    /// Congelado, o painel espera "Retomar" no lugar dela.
    var showsEntry: Bool { frozen == nil && (remote.map(\.showsEntry) ?? showsLocalEntry) }
    private var showsLocalEntry = false
    /// Servidor em que este painel está por SSH.
    private(set) var remote: Remote? {
        // O que foi escrito para o servidor não pode ficar a um Return de rodar neste Mac.
        didSet {
            guard oldValue != nil, remote == nil else { return }
            entry.clear()
            failure = nil
            if rescue?.host != nil { rescue?.stop() }
        }
    }
    let entry = Entry()
    /// Último comando, se terminou em erro e a pessoa ainda não dispensou a oferta.
    private(set) var failure: Rescue.Failure?
    private(set) var rescue: RescueSession?
    private var names: Set<String> = []
    /// Comandos que o shell em uso sabe executar.
    var knownNames: Set<String> { remote?.names ?? names }
    var history: History { remote?.history ?? HistoryStore.shared.history }
    private var terminalTitle = AgentTitle("") { didSet { titleChanged(from: oldValue) } }
    var search: Search?
    /// Anexos escolhidos, ainda fora do campo do agente.
    var attachments: [URL] = []
    var attachmentError: String?
    var dictation: Dictation?
    private(set) var isDropTarget = false

    struct Search: Equatable { var query = ""; var total: Int?; var selected: Int? }

    /// O Claude foi encerrado para liberar memória. A conversa ficou gravada por ele e volta com `--resume`.
    private(set) var frozen: Frozen?
    struct Frozen { let session: UUID, date: Date, memory: UInt64, title: String }

    @ObservationIgnored private let token = UUID().uuidString
    @ObservationIgnored private var isReady = false
    /// Comando para rodar assim que o shell abrir.
    @ObservationIgnored var firstCommand: String?
    @ObservationIgnored private var started = Date.now
    @ObservationIgnored private var eventCount = 0
    @ObservationIgnored private var hasPendingTasks = false
    /// Só um UUID vai para a linha de comando: qualquer programa pode imitar um evento do agente.
    @ObservationIgnored private var sessionID: UUID?
    @ObservationIgnored private var device: dev_t?
    @ObservationIgnored var onFocus: () -> Void = {}
    @ObservationIgnored var onExit: () -> Void = {}
    @ObservationIgnored var onActivity: () -> Void = {}

    init(id: UUID = UUID(), directory: String) {
        self.id = id
        let directory = FileManager.default.fileExists(atPath: directory) ? directory : NSHomeDirectory()
        self.directory = directory
        let shell = Bundle.main.resourceURL!.appending(path: "shell").path
        var environment = [
            "ZDOTDIR": shell + "/zsh",
            "EPICTETO_SHELL": shell,
            "EPICTETO_TOKEN": token,
            "EPICTETO_SOCKET": PermissionServer.path,
        ]
        environment["EPICTETO_ZDOTDIR"] = ProcessInfo.processInfo.environment["ZDOTDIR"]
        terminal = TerminalView(directory: directory, environment: environment)
        repository = Repository(containing: directory)
        terminal.onEvent = { [weak self] in self?.handle($0) }
        terminal.onRedirectInput = { [weak self] in
            guard let self, self.showsEntry else { return false }
            self.entry.focusRequest += 1
            return true
        }
        terminal.onDrop = { [weak self] in self?.insert(files: $0) ?? false }
        entry.pane = self
    }

    /// Só o zsh recebe a nossa integração. Outros shells funcionam como terminal comum, sem a faixa da entrada.
    static let hasIntegration = getpwuid(getuid()).map { String(cString: $0.pointee.pw_shell).hasSuffix("/zsh") } ?? false

    /// Executa o comando exato no shell. Devolve `false` se ele ainda está ocupado.
    func run(_ command: String) -> Bool {
        if let remote { return remote.run(command) }
        guard isReady else { return false }
        isReady = false
        terminal.send(ShellEvent.submission(of: command))
        return true
    }

    var isRunning: Bool { command != nil || agent != nil }

    var title: String {
        // Depois que o Claude sai, o título do terminal volta a ser do shell.
        if let frozen { return frozen.title }
        if agent != nil {
            let name = terminalTitle.name
            // Muitos temas do zsh põem o comando no título antes de o agente abrir.
            return name.isEmpty || command?.hasPrefix(name) == true ? agent!.name : name
        }
        if let remote { return remote.command?.components(separatedBy: .newlines)[0] ?? (remote.stage == .active ? URL(filePath: remote.directory).lastPathComponent : remote.host) }
        if let command { return command.components(separatedBy: .newlines)[0] }
        return directory == NSHomeDirectory() ? "Início" : URL(filePath: directory).lastPathComponent
    }

    /// Por SSH, a pasta deste Mac não diz mais onde a pessoa está: quem agrupa é o servidor.
    var project: String {
        remote?.host ?? repository?.name ?? (directory == NSHomeDirectory() ? "Início" : URL(filePath: directory).lastPathComponent)
    }

    /// ⌘K. Com um programa aberto apaga só o histórico e pede que ele se redesenhe: nunca digita nada nele.
    func clear() {
        terminal.perform("clear_screen")
        if isRunning { terminal.requestRedraw() }
    }

    private func handle(_ event: TerminalEvent) {
        switch event {
        case .title(let title): terminalTitle = AgentTitle(title)
        case .message(ShellEvent.channel, let body):
            if let remote, let event = ShellEvent(body: body, token: remote.token) {
                if case .prompt = event { setAgent(nil) }
                remote.handle(event)
                return
            }
            guard let event = ShellEvent(body: body, token: token) else { return }
            switch event {
            case .prompt(let directory):
                command = nil
                remote = nil
                setAgent(nil)
                if self.directory != directory || repository != Repository(containing: directory) { self.directory = directory }
            case .started(let command, _):
                self.command = command
                failure = nil
                frozen = nil
                sessionID = nil
                isReady = false
                started = .now
                // Comando rápido não tira a entrada do lugar: o que for digitado enquanto isso já é o próximo.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                    if let self, !self.isReady { self.showsLocalEntry = false }
                }
            case .finished(let code):
                if let command {
                    HistoryStore.shared.add(.init(command: command, date: started, directory: directory, project: project, exitCode: code))
                    // Sair de um servidor devolve o código do último comando de lá.
                    if remote == nil { finished(command, exitCode: code) }
                }
                command = nil
                remote = nil
            case .ready(let text):
                isReady = true
                showsLocalEntry = true
                if !text.isEmpty { entry.text = text }
                if let firstCommand { self.firstCommand = nil; _ = run(firstCommand) }
            case .names(let names, let file):
                self.names = names
                HistoryStore.shared.load(shellFile: file)
            case .history, .files, .unsupported: break
            }
        case .message(RemoteShell.channel, let body): remote?.send(to: body)
        case .message(AgentEvent.channel, let body):
            guard let event = AgentEvent(body: body), command != nil else { return }
            if agent == nil { agent = Agent(rawValue: event.agent) }
            // `cd pasta && claude` não passa pelo prompt: só o agente sabe onde está.
            if case .sessionStarted = event.kind, !event.directory.isEmpty, event.directory != directory { directory = event.directory }
            eventCount += 1
            if let id = UUID(uuidString: event.sessionID) { sessionID = id }
            // Com tarefas em segundo plano o título fica parado, mas o trabalho continua.
            if case .stopped(let response, let pending) = event.kind {
                hasPendingTasks = pending > 0
                lastResponse = response.split(separator: "\n").first.map(String.init) ?? ""
            } else { hasPendingTasks = false }
            activity.apply(event.kind)
        case .searchTotal(let total): search?.total = total
        case .searchSelected(let index): search?.selected = index
        case .openURL(let text):
            if let url = URL(string: text), ["http", "https", "mailto"].contains(url.scheme) { NSWorkspace.shared.open(url) }
        case .focused: onFocus()
        case .dropTarget(let isOver): isDropTarget = isOver
        case .answerKey: if case .needsYou = activity { settle(after: 2) }
        case .exited: onExit()
        default: break
        }
    }

    private func setAgent(_ new: Agent?) {
        guard agent != new else { return }
        agent = new
        activity = .idle
        rescueChanged()
    }

    // MARK: Claude em segundo plano

    /// Enquanto o Claude resolve uma falha, as seguintes não viram oferta.
    func finished(_ command: String, exitCode: Int) { if rescue?.isRunning != true { failure = .init(command: command, exitCode: exitCode) } }

    func dismissFailure() { failure = nil }

    /// Resolve a falha oferecida. Só roda por um clique ou pelo atalho.
    func resolve() {
        guard let failure, rescue?.isRunning != true else { return }
        open(rescue: failure, output: Rescue.output(of: failure.command, in: terminal.text(scrollback: true)), question: nil)
    }

    /// Pergunta feita na barra de um servidor. Devolve `false` se o Claude ainda está ocupado com outra.
    func ask(_ question: String) -> Bool {
        guard remote != nil, rescue?.isRunning != true else { return false }
        open(rescue: nil, output: "", question: question)
        return true
    }

    private func open(rescue failure: Rescue.Failure?, output: String, question: String?) {
        self.failure = nil
        rescue = RescueSession(failure: failure, output: output, question: question, directory: directory, root: repository?.root, remote: remote) { [weak self] in self?.rescueChanged() }
        rescueChanged()
    }

    func closeRescue() {
        rescue?.stop()
        rescue = nil
    }

    /// Conta como agente para a cafeína, a ilha e "aguardando". Um agente aberto no terminal tem a vez.
    private func rescueChanged() {
        guard agent == nil else { return }
        activity = rescue?.isRunning != true ? .idle : rescue!.asks.first.map { .needsYou("\($0.title): \($0.detail)") } ?? .working
    }

    /// Quem pede algo neste painel.
    var speaker: String { agent == nil && rescue?.isRunning == true ? "Claude" : kind }

    /// O pedido pode chegar antes do evento do outro hook, que roda ao mesmo tempo.
    func asked(_ request: PermissionRequest) {
        if case .needsYou = activity { return }
        activity = .needsYou("Quer " + (request.isCommand ? "rodar \(request.detail)" : "usar \(request.tool)"))
    }

    /// A ilha respondeu ao pedido: com permissão ou sem, o agente volta a trabalhar.
    func answered() { if case .needsYou = activity { activity = .working } }

    /// Escreve e envia. Nunca com um pedido aberto, em que Return aprovaria.
    func reply(_ text: String) {
        guard agent != nil, activity == .finished || activity == .idle else { return }
        terminal.paste(Destination.printable(text))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self, self.agent != nil, self.activity == .finished || self.activity == .idle else { return }
            self.terminal.send("\r")
        }
    }

    private func titleChanged(from old: AgentTitle) {
        if agent != nil, terminalTitle.isBusy, case .needsYou = activity { activity = .working }
        if old.isBusy, !terminalTitle.isBusy { settle(after: 3) }
    }

    /// Se nenhum evento explicar a parada nesse tempo, o agente foi interrompido, falhou ou teve o pedido negado.
    private func settle(after seconds: Double) {
        let events = eventCount
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, self.agent != nil, self.eventCount == events, !self.hasPendingTasks, !self.terminalTitle.isBusy, !self.terminalTitle.isAsking else { return }
            switch self.activity {
            case .working, .needsYou: self.activity = .idle
            default: break
            }
        }
    }

    // MARK: Congelar

    /// Claude parado, sem tarefas pendentes, com uma conversa que o `--resume` sabe abrir.
    var canFreeze: Bool {
        agent == .claude && sessionID != nil && remote == nil && !hasPendingTasks && (activity == .idle || activity == .finished)
    }

    /// Encerra o Claude para liberar a memória dele e dos servidores MCP. O shell continua aberto.
    func freeze() {
        guard canFreeze, let sessionID, let device = terminalDevice,
              let pid = ProcessTable.current().processes(on: device).first(where: { Agent(executable: ProcessTable.path(of: $0)) == .claude }) else { return }
        frozen = Frozen(session: sessionID, date: .now, memory: memory, title: title)
        // Sem o teclado no terminal, Return chega ao botão de retomar em vez de ir para o shell escondido.
        if terminal.window?.firstResponder === terminal { terminal.window?.makeFirstResponder(nil) }
        // Com SIGINT ele sai em cerca de um segundo, com código 0, mesmo com texto no campo. Esse texto se perde.
        kill(pid, SIGINT)
    }

    /// Abre a conversa de novo pela função do shell, que liga os hooks do app.
    func resume() {
        guard let frozen, isReady else { return }
        // O Claude reescreve a conversa ao retomar. Sem limpar, ela apareceria duas vezes.
        terminal.perform("clear_screen")
        _ = run("claude --resume \(frozen.session.uuidString.lowercased())")
    }

    /// Última vez que um programa escreveu no terminal. Vale também para abas escondidas.
    var lastOutput: Date {
        var info = stat()
        guard let tty = terminal.tty, stat(tty, &info) == 0 else { return .distantPast }
        return Date(timeIntervalSince1970: Double(info.st_mtimespec.tv_sec))
    }

    /// Terminal deste painel, para achar os processos dele na tabela do sistema.
    var terminalDevice: dev_t? {
        if device == nil, let tty = terminal.tty {
            var info = stat()
            if stat(tty, &info) == 0 { device = info.st_rdev }
        }
        return device
    }

    func update(memory: UInt64, agent: Agent?, server: RemoteShell.Connection?) {
        if self.memory != memory { self.memory = memory }
        if remote?.connection != server, command != nil { remote = server.map { Remote($0, pane: self) } }
        // Agente no servidor não é um processo deste Mac: só os eventos dele contam.
        if command != nil, remote == nil { setAgent(agent) }
        // Um segundo sem novidade na tela, para não digitar no meio da abertura da sessão.
        if let remote, remote.stage == .offered, Remote.always.contains(remote.host), lastOutput.timeIntervalSinceNow < -1 { remote.activate() }
    }
}
