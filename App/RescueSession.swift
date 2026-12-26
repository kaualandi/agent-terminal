import AppKit
import Core

/// Um Claude em segundo plano, aberto por um clique da pessoa. Fala com ele por JSON e decide o que roda sem perguntar.
@MainActor @Observable
final class RescueSession {
    enum Outcome: Equatable { case resolved, answered, stopped, undone, failed(String) }

    struct Step: Identifiable {
        let id: String, tool: String, detail: String
        var isRepeat = false, isApproved = false, isDenied = false
        var started = Date.now
        var ended: Date?
        var failed = false
    }

    struct Ask: Identifiable {
        let id: String, title: String, detail: String, reason: String?
        fileprivate let step: String
        fileprivate let decide: (Bool) -> Void
    }

    let id = UUID()
    let host: String?
    let directory: String
    let started = Date.now
    private(set) var ended: Date?
    private(set) var steps: [Step] = []
    private(set) var asks: [Ask] = []
    private(set) var outcome: Outcome?
    private(set) var text = ""
    private(set) var changes: [FileDiff] = []
    private(set) var undoError: String?
    var isRunning: Bool { outcome == nil }

    @ObservationIgnored private let failure: Rescue.Failure?
    @ObservationIgnored private let root: String?
    @ObservationIgnored private let connection: RemoteShell.Connection?
    @ObservationIgnored private let remoteDirectory: String
    @ObservationIgnored private let onChange: () -> Void
    @ObservationIgnored private let process = Process()
    @ObservationIgnored private let input = Pipe()
    @ObservationIgnored private let writes = DispatchQueue(label: "rescue.input")
    @ObservationIgnored private var commands: [Process] = []
    /// Conteúdo de cada arquivo antes da primeira edição e depois da última. `nil` é arquivo que não existe.
    @ObservationIgnored private var before: [String: Data?] = [:]
    @ObservationIgnored private var after: [String: Data?] = [:]

    /// `question` vem da barra de digitação. Sem ela, o assunto é a falha.
    init(failure: Rescue.Failure?, output: String = "", question: String? = nil, directory: String, root: String?, remote: Remote?, onChange: @escaping () -> Void) {
        (self.failure, self.directory, self.onChange) = (failure, directory, onChange)
        self.root = remote == nil ? Rescue.editableRoot(root) : nil
        (host, connection, remoteDirectory) = (remote?.host, remote?.connection, remote?.directory ?? "")
        let prompt = question ?? failure.map { Rescue.prompt(for: $0, output: output, directory: remote?.directory ?? directory, host: remote?.host) } ?? ""
        start(prompt)
    }

    // MARK: Processo

    private func start(_ prompt: String) {
        // O shell da pessoa sabe onde está o Claude. O que o `.zshrc` ler do teclado não pode comer o pedido.
        let launcher = #"exec 3<&0; exec /bin/zsh -ilc 'exec claude "$@" <&3 3<&-' claude "$@" </dev/null"#
        var arguments = ["-p", "--verbose", "--input-format", "stream-json", "--output-format", "stream-json", "--permission-prompt-tool", "stdio",
                         "--restricted", "--strict-mcp-config", "--disable-slash-commands", "--session-id", id.uuidString.lowercased(), "--append-system-prompt", Rescue.instructions(host: host)]
        // No servidor ele não tem nenhuma ferramenta deste Mac.
        arguments += connection != nil ? ["--tools", "", "--allowedTools", RescueMessage.serverTool] : ["--tools", "Read,Grep,Glob,Edit,Write,Bash"]
        if let root, root != directory { arguments += ["--add-dir", root] }
        process.executableURL = URL(filePath: "/bin/zsh")
        process.arguments = ["-fc", launcher, "claude"] + arguments
        process.currentDirectoryURL = URL(filePath: directory)
        let output = Pipe(), errors = Pipe()
        (process.standardInput, process.standardOutput, process.standardError) = (input, output, errors)
        // Escrever para um Claude que já saiu devolve erro em vez de derrubar o app.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        do { try process.run() } catch { finish(.failed(error.localizedDescription)); return }
        send(RescueMessage.opening(prompt, onServer: connection != nil))
        let process = process
        // Uma thread para cada leitura. `FileHandle.bytes` usa uma fila só, e um Claude parado num pedido prenderia os outros.
        DispatchQueue.global().async { [weak self] in
            var pending = Data()
            while case let chunk = output.fileHandleForReading.availableData, !chunk.isEmpty {
                pending += chunk
                while let end = pending.firstIndex(of: 10) {
                    let messages = RescueMessage.parse(Data(pending[..<end]))
                    pending = Data(pending[(end + 1)...])
                    if !messages.isEmpty { DispatchQueue.main.async { self?.receive(messages) } }
                }
            }
        }
        DispatchQueue.global().async { [weak self] in
            let message = String(decoding: errors.fileHandleForReading.readDataToEndOfFile().suffix(400), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            process.waitUntilExit()
            // Depois da última mensagem, que pode ainda estar a caminho.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self?.exited(process.terminationStatus, message) }
        }
    }

    private func send(_ data: Data) {
        let file = input.fileHandleForWriting
        writes.async { try? file.write(contentsOf: data) }
    }

    private func exited(_ status: Int32, _ message: String) {
        finish(.failed(status == 127 ? "O Claude Code não foi encontrado neste Mac." : message.isEmpty ? "O Claude saiu com código \(status)." : message))
    }

    /// Encerra tudo o que este Claude abriu. Pedidos sem resposta contam como negados.
    func stop() { finish(.stopped) }

    private func finish(_ outcome: Outcome) {
        guard isRunning else { return }
        self.outcome = outcome
        ended = .now
        for ask in asks { if let step = steps.firstIndex(where: { $0.id == ask.step }) { steps[step].isDenied = true } }
        asks = []
        for index in steps.indices where steps[index].ended == nil { (steps[index].ended, steps[index].failed) = (.now, true) }
        for command in commands where command.isRunning { command.terminate() }
        let file = input.fileHandleForWriting
        writes.async { try? file.close() }
        // Depois da resposta ele sai sozinho e termina de gravar a conversa. Só insiste se demorar.
        let process = process
        DispatchQueue.main.asyncAfter(deadline: .now() + (outcome == .stopped ? 0 : 5)) { if process.isRunning { process.terminate() } }
        for path in before.keys { after[path] = .some(FileManager.default.contents(atPath: path)) }
        showChanges()
        onChange()
    }

    // MARK: Mensagens

    private func receive(_ messages: [RescueMessage]) {
        guard isRunning else { return }
        for message in messages {
            switch message {
            case .started(let tool, let id, let input):
                let command = input["command"]
                let path = (input["file_path"] ?? input["path"]).map { root != nil && $0.hasPrefix(root! + "/") ? String($0.dropFirst(root!.count + 1)) : $0 }
                let detail = command ?? input["pattern"] ?? path ?? ""
                steps.append(Step(id: id, tool: tool, detail: PermissionRequest.visible(detail), isRepeat: command != nil && command == failure?.command))
            case .ended(let id, let failed):
                guard let index = steps.firstIndex(where: { $0.id == id }) else { break }
                (steps[index].ended, steps[index].failed) = (.now, failed)
            case .asks(let tool, let id, let request, let input):
                if isGranted(tool, input) { allow(tool, request, input); break }
                guard let shown = PermissionRequest(tool: tool, input: input.values) else { send(RescueMessage.deny(request)); break }
                ask(shown.isCommand ? "Quer rodar neste Mac" : ["Edit", "Write"].contains(tool) ? "Quer editar este arquivo" : "Quer usar \(shown.tool)", shown.detail, reason: input["description"], step: id) { [weak self] allowed in
                    if allowed { self?.allow(tool, request, input) } else { self?.send(RescueMessage.deny(request)) }
                }
            case .calls("tools/call", let rpc, let request, let step, let input): call(input["command"] ?? "", reason: input["motivo"], rpc: rpc, request: request, step: step)
            case .calls(let method, let rpc, let request, _, let input): send(RescueMessage.answer(request, rpc: rpc, method: method, input))
            case .finished(let text, let failed):
                self.text = PermissionRequest.visible(text)
                let repeated = steps.last { $0.isRepeat && $0.ended != nil }
                finish(failed ? .failed(self.text) : repeated?.failed == false ? .resolved : .answered)
            }
        }
    }

    /// O clique em "Resolver" libera duas coisas: editar dentro do projeto e repetir o comando que falhou.
    private func isGranted(_ tool: String, _ input: RescueMessage.Input) -> Bool {
        switch tool {
        case "Edit", "Write": Rescue.canEdit(input["file_path"] ?? "", in: root)
        case "Bash": input["command"] == failure?.command && Set(input.values.keys).isSubset(of: ["command", "description", "timeout"])
        default: false
        }
    }

    private func allow(_ tool: String, _ request: String, _ input: RescueMessage.Input) {
        if ["Edit", "Write"].contains(tool), let path = input["file_path"], before[path] == nil { before[path] = .some(FileManager.default.contents(atPath: path)) }
        send(RescueMessage.allow(request, input))
    }

    // MARK: Pedidos

    private func ask(_ title: String, _ detail: String, reason: String?, step: String, decide: @escaping (Bool) -> Void) {
        asks.append(Ask(id: UUID().uuidString, title: title, detail: detail, reason: reason.map(PermissionRequest.visible), step: step, decide: decide))
        onChange()
    }

    func answer(_ ask: Ask, allowed: Bool) {
        guard isRunning, let index = asks.firstIndex(where: { $0.id == ask.id }) else { return }
        asks.remove(at: index)
        if let step = steps.firstIndex(where: { $0.id == ask.step }) { (steps[step].isApproved, steps[step].isDenied, steps[step].started) = (allowed, !allowed, .now) }
        ask.decide(allowed)
        onChange()
    }

    // MARK: Servidor

    private func call(_ command: String, reason: String?, rpc: Int, request: String, step: String) {
        if Rescue.onlyReads(command) { run(command, limit: 60, rpc: rpc, request: request); return }
        ask("Quer rodar em \(host ?? "")", PermissionRequest.visible(command), reason: reason, step: step) { [weak self] allowed in
            if allowed { self?.run(command, limit: 1800, rpc: rpc, request: request) }
            else { self?.send(RescueMessage.answer(request, rpc: rpc, output: RescueMessage.denied, failed: true)) }
        }
    }

    private func run(_ command: String, limit: Double, rpc: Int, request: String) {
        guard let connection else { return }
        let ssh = Process(), output = Pipe()
        ssh.executableURL = URL(filePath: "/usr/bin/ssh")
        ssh.arguments = Rescue.sshArguments(connection, command: command, directory: remoteDirectory)
        ssh.currentDirectoryURL = URL(filePath: directory)
        (ssh.standardInput, ssh.standardOutput, ssh.standardError) = (FileHandle.nullDevice, output, output)
        do { try ssh.run() } catch { send(RescueMessage.answer(request, rpc: rpc, output: error.localizedDescription, failed: true)); return }
        commands.append(ssh)
        let deadline = Task { try await Task.sleep(for: .seconds(limit)); ssh.terminate() }
        DispatchQueue.global().async { [weak self] in
            // Só o fim interessa, e a saída pode não caber na memória.
            var text = Data()
            while case let chunk = output.fileHandleForReading.availableData, !chunk.isEmpty { text = (text + chunk).suffix(30_000) }
            ssh.waitUntilExit()
            deadline.cancel()
            let isCut = ssh.terminationReason == .uncaughtSignal, status = ssh.terminationStatus
            let end = isCut ? "[passou de \(Int(limit)) s e foi interrompido; pode ainda estar rodando no servidor]" : "[código \(status)]"
            let answer = RescueMessage.answer(request, rpc: rpc, output: String(decoding: text, as: UTF8.self) + "\n" + end, failed: isCut || status != 0)
            DispatchQueue.main.async { self?.send(answer) }
        }
    }

    // MARK: Desfazer

    private func showChanges() {
        let pairs = before.sorted { $0.key < $1.key }.compactMap { path, old -> (String, Data, Data)? in
            let new = after[path] ?? nil
            return old == new ? nil : (root != nil && path.hasPrefix(root! + "/") ? String(path.dropFirst(root!.count + 1)) : path, old ?? Data(), new ?? Data())
        }
        guard !pairs.isEmpty else { return }
        Task {
            changes = await Task.detached { pairs.flatMap { FileDiff.between(String(decoding: $1, as: UTF8.self), String(decoding: $2, as: UTF8.self), name: $0) } }.value
        }
    }

    /// Só desfaz se ninguém mexeu nos arquivos depois. Ou volta tudo, ou nada.
    func undo() {
        let files = FileManager.default
        let edited = before.filter { path, old in after[path] != .some(old) }
        if let changed = edited.keys.first(where: { files.contents(atPath: $0) != after[$0] ?? nil }) {
            undoError = "\(URL(filePath: changed).lastPathComponent) mudou depois da edição do Claude, então nada foi desfeito."
            return
        }
        do {
            for (path, old) in edited {
                if let old { try old.write(to: URL(filePath: path)) } else { try files.trashItem(at: URL(filePath: path), resultingItemURL: nil) }
            }
            (before, changes, undoError, outcome) = ([:], [], nil, .undone)
        } catch { undoError = error.localizedDescription }
    }
}
