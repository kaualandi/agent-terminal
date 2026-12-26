import Core
import SwiftUI

/// Shell aberto por SSH dentro de um painel. Existe enquanto a conexão durar.
@MainActor @Observable
final class Remote {
    enum Stage: Equatable { case offered, declined, connecting, active, failed(String) }

    let connection: RemoteShell.Connection
    var host: String { connection.host }
    fileprivate(set) var stage = Stage.offered
    private(set) var directory = "~"
    private(set) var command: String?
    private(set) var showsEntry = false
    private(set) var names: Set<String> = []
    private(set) var history = History()
    @ObservationIgnored private var shell: RemoteShell?
    @ObservationIgnored private var isReady = false
    @ObservationIgnored private var started = Date.now
    @ObservationIgnored private var folders: [String: [String]] = [:]
    @ObservationIgnored private var requested: Set<String> = []
    /// O servidor recebe um segredo só dele. O da sessão local nunca sai deste Mac.
    @ObservationIgnored let token = UUID().uuidString
    @ObservationIgnored private unowned let pane: Pane

    init(_ connection: RemoteShell.Connection, pane: Pane) { (self.connection, self.pane) = (connection, pane) }

    // MARK: Ativação

    static var always: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: "remoteHosts") ?? []) }
        set { UserDefaults.standard.set(newValue.sorted(), forKey: "remoteHosts") }
    }

    func activate() {
        stage = .connecting
        shell = nil
        pane.terminal.send(RemoteShell.loader)
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            if self?.stage == .connecting { self?.stage = .failed("O servidor não respondeu. Os recursos precisam de bash 4 ou zsh.") }
        }
    }

    func decline() { stage = .declined }

    /// O servidor desligou o eco e espera o script.
    func send(to shell: String) {
        guard stage == .connecting, self.shell == nil else { return }
        guard let kind = RemoteShell(rawValue: shell) else {
            pane.terminal.send(".\n")
            stage = .failed("Os recursos precisam de bash 4 ou zsh.")
            return
        }
        self.shell = kind
        func read(_ path: String) -> String { (try? String(contentsOf: Bundle.main.resourceURL!.appending(path: "shell/" + path), encoding: .utf8)) ?? "" }
        let header = "EPICTETO_TOKEN=\(token)\n"
        // Empurra o que já estava na tela para o histórico de rolagem, com a linha de ativação junto.
        let clean = "\nprintf '\\n%.0s' $(seq ${LINES:-24}); printf '\\33[H\\33[J'\n"
        pane.terminal.send(RemoteShell.payload(header + (kind == .bash ? read("remote/remote.bash") : "_at_key='\\e[9002~'\n" + read("integration.zsh") + read("remote/remote.zsh")) + clean))
    }

    // MARK: Sessão

    func handle(_ event: ShellEvent) {
        guard stage == .connecting || stage == .active else { return }
        switch event {
        case .prompt(let directory):
            command = nil
            folders = [:]
            requested = []
            self.directory = directory
        case .started(let command, _):
            self.command = command
            pane.dismissFailure()
            isReady = false
            started = .now
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                if let self, !self.isReady { self.showsEntry = false }
            }
        case .finished(let code):
            if let command {
                history.add(.init(command: command, date: started, directory: directory, project: host, exitCode: code))
                pane.finished(command, exitCode: code)
            }
            command = nil
        case .ready(let text):
            stage = .active
            isReady = true
            showsEntry = true
            if !text.isEmpty { pane.entry.text = text }
        case .names(let names, _): self.names = names
        case .history(let commands): history = History(commands.map { HistoryEntry(command: $0, date: .distantPast, project: host) })
        case .files(let files, let folder):
            folders[folder] = files
            pane.entry.refresh()
        case .unsupported: stage = .failed("Este servidor usa um bash anterior ao 4.")
        }
    }

    func run(_ command: String) -> Bool {
        guard isReady, let shell else { return false }
        isReady = false
        pane.terminal.send(shell.submission(of: command))
        return true
    }

    /// Responde com o que já se sabe e pergunta ao servidor o que falta. A resposta refaz as sugestões.
    func files(in folder: String) -> [String] {
        if folders[folder] == nil, isReady, requested.insert(folder).inserted { pane.terminal.send(RemoteShell.listing(of: folder)) }
        return folders[folder] ?? []
    }
}

/// Ícone e nome do servidor. Presente em todo lugar onde a pessoa pode digitar ou escolher a sessão.
struct ServerSeal: View {
    let remote: Remote
    /// A toolbar já tem o vidro dela em volta do botão.
    var isInToolbar = false

    var body: some View {
        let menu = Menu {
            if remote.stage == .declined { Button("Ativar recursos neste servidor") { remote.activate() } }
            Toggle("Sempre neste servidor", isOn: Binding { Remote.always.contains(remote.host) } set: {
                if $0 { Remote.always.insert(remote.host) } else { Remote.always.remove(remote.host) }
            })
        } label: {
            if isInToolbar { name } else {
                name.foregroundStyle(.purple).padding(.horizontal, 8).padding(.vertical, 3).background(.purple.opacity(0.18), in: .capsule)
            }
        }
        .menuIndicator(.hidden).fixedSize()
        if isInToolbar { menu } else { menu.menuStyle(.button).buttonStyle(.plain) }
    }

    private var name: some View {
        Label(remote.host.count > 28 ? remote.host.prefix(27) + "…" : remote.host, image: "dns")
            .labelStyle(.titleAndIcon)
            .fontWeight(.semibold)
            .lineLimit(1)
            .fixedSize()
            .accessibilityLabel("Servidor \(remote.host)")
    }
}

/// Oferta de recursos logo depois que a conexão abre.
struct RemoteBar: View {
    let remote: Remote

    var body: some View {
        Group {
            switch remote.stage {
            case .connecting:
                HStack(spacing: 12) {
                    ServerSeal(remote: remote)
                    ProgressView().controlSize(.small)
                    Text("Ativando recursos…").foregroundStyle(.muted)
                    Spacer()
                }
            case .failed(let message): layouts(Text(message).foregroundStyle(.muted))
            default: layouts(offer)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
    }

    /// Em linha quando cabe, empilhado em painel estreito.
    private func layouts(_ text: some View) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { ServerSeal(remote: remote); text.fixedSize(); Spacer(); actions }
            VStack(alignment: .leading, spacing: 8) { ServerSeal(remote: remote); text; HStack { actions; Spacer() } }
            VStack(alignment: .leading, spacing: 8) { ServerSeal(remote: remote); text; actions }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var offer: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Ativar recursos neste servidor").fontWeight(.semibold)
            Text("Traz blocos, autocomplete e histórico para esta sessão.").font(.subheadline).foregroundStyle(.muted)
        }
    }

    @ViewBuilder private var actions: some View {
        Button(remote.stage == .offered ? "Ativar" : "Tentar de novo") { remote.activate() }.buttonStyle(.borderedProminent).fixedSize()
        if remote.stage == .offered {
            Button("Sempre neste servidor") { Remote.always.insert(remote.host); remote.activate() }.fixedSize()
        }
        Button("Agora não") { remote.decline() }.fixedSize()
    }
}
