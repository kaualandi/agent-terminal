import Core
import SwiftUI

/// Vidro central, no estilo do Spotlight, para a paleta de comandos e a nova sessão.
struct Palette: View {
    @Environment(AppModel.self) private var model
    let kind: AppModel.Palette

    var body: some View {
        ZStack(alignment: .top) {
            // Escurece sem desfocar: vidro sobre vidro perderia a leitura.
            Color.black.opacity(0.25).ignoresSafeArea().onTapGesture { model.closePalette() }.accessibilityHidden(true)
            Group { if kind == .commands { CommandPalette() } else { NewSession() } }
                .frame(maxWidth: 640)
                .glassEffect(in: .rect(cornerRadius: 24))
                .padding(.horizontal, 24)
                .padding(.top, 90)
        }
        .onExitCommand { model.closePalette() }
        .accessibilityAddTraits(.isModal)
    }
}

private struct PaletteField: View {
    @Environment(AppModel.self) private var model
    let prompt: String, symbol: String
    @Binding var text: String
    let move: (Int) -> Void, tab: () -> Void, submit: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(.muted).accessibilityHidden(true)
            TextField(prompt, text: $text).textFieldStyle(.plain).focused($focused).onSubmit(submit)
                .onKeyPress(.downArrow) { move(1); return .handled }
                .onKeyPress(.upArrow) { move(-1); return .handled }
                // Sem isto, Tab levaria o teclado para o terminal atrás da paleta.
                .onKeyPress(.tab) { tab(); return .handled }
                // Com texto escrito, o campo usaria Esc para sugerir palavras.
                .onKeyPress(.escape) { model.closePalette(); return .handled }
        }
        .font(.title2)
        .padding(.horizontal, 20)
        .frame(height: 56)
        // Só depois que o campo entra na janela. Antes disso, o foco às vezes fica com a entrada.
        .onAppear { DispatchQueue.main.async { focused = true } }
    }
}

private struct CommandPalette: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var selection = 0

    private var found: [Action] {
        Action.allCases.filter { $0.isEnabled(model) && (query.isEmpty || $0.title.localizedStandardContains(query) || $0.group.localizedStandardContains(query)) }
    }

    var body: some View {
        let found = found
        VStack(spacing: 0) {
            PaletteField(prompt: "Buscar uma ação", symbol: "command", text: $query, move: move, tab: { move(1) }) { run(found.indices.contains(selection) ? found[selection] : nil) }
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(found.enumerated()), id: \.element) { index, action in
                            if index == 0 || found[index - 1].group != action.group {
                                Text(action.group).font(.subheadline).fontWeight(.semibold).foregroundStyle(.muted)
                                    .padding(.horizontal, 10).padding(.top, 10).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
                            }
                            SuggestionRow(isSelected: index == selection) { run(action) } content: {
                                Image(systemName: action.symbol).frame(width: 20)
                                Text(action.title)
                                Spacer()
                                if let shortcut = action.shortcut { Text(shortcut.text).opacity(0.7).monospacedDigit() }
                            }
                            .id(action)
                        }
                        if found.isEmpty { Text("Nenhuma ação com esse nome").foregroundStyle(.muted).padding(10) }
                    }
                    .padding(10)
                }
                .frame(maxHeight: 560)
                .fixedSize(horizontal: false, vertical: true)
                .onChange(of: selection) { if found.indices.contains(selection) { proxy.scrollTo(found[selection]) } }
            }
        }
        .onChange(of: query) { selection = 0 }
    }

    private func move(_ step: Int) { selection = min(max(selection + step, 0), max(found.count - 1, 0)) }

    private func run(_ action: Action?) {
        guard let action else { return }
        model.closePalette()
        // Depois que a paleta devolve o teclado, para "Buscar" e "Abrir arquivo" poderem pegá-lo.
        DispatchQueue.main.async { action.perform(model) }
    }
}

private struct NewSession: View {
    @Environment(AppModel.self) private var model
    @State private var task = ""
    @State private var agent: Agent? = .claude
    @AppStorage("worktree") private var usesWorktree = true
    @State private var selection = 0
    @State private var projects: [String] = []
    @State private var isStarting = false
    @State private var error: String?

    private var project: String? { projects.indices.contains(selection) ? projects[selection] : nil }
    private var repository: Repository? { project.flatMap(Repository.init(containing:)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaletteField(prompt: agent == nil ? "Comando inicial, opcional" : "O que o \(agent!.name) deve fazer?", symbol: agent?.symbol ?? "terminal", text: $task, move: move, tab: nextAgent, submit: start)
            Divider()
            HStack(spacing: 16) {
                Picker("Agente", selection: $agent) {
                    Text("Claude").tag(Agent?.some(.claude))
                    Text("Codex").tag(Agent?.some(.codex))
                    Text("Shell").tag(Agent?.none)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                Label(project.map { URL(filePath: $0).lastPathComponent } ?? "Sem projeto", systemImage: "folder").lineLimit(1).foregroundStyle(.muted)
                Spacer()
                Toggle("Criar worktree isolada", isOn: Binding { usesWorktree && repository != nil } set: { usesWorktree = $0 }).toggleStyle(.switch).controlSize(.small).disabled(repository == nil)
                    .help("Uma cópia do projeto em pasta e branch próprias, para o agente não mexer na sua (⌘B)")
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                Text("Projetos recentes").font(.subheadline).fontWeight(.semibold).foregroundStyle(.muted).padding(.horizontal, 10).padding(.vertical, 4)
                ForEach(Array(projects.enumerated()), id: \.element) { index, path in
                    SuggestionRow(isSelected: index == selection) { selection = index } content: {
                        Image(systemName: "folder").frame(width: 20)
                        Text(URL(filePath: path).lastPathComponent)
                        Spacer()
                        Text((path as NSString).abbreviatingWithTildeInPath).font(.subheadline).opacity(0.7).lineLimit(1).truncationMode(.middle)
                    }
                }
                SuggestionRow(isSelected: false) { choose() } content: {
                    Image(systemName: "folder.badge.plus").frame(width: 20)
                    Text("Escolher pasta…")
                }
            }
            .padding(10)
            if let error { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Color.removed).padding(.horizontal, 20).padding(.bottom, 10) }
            Divider()
            HStack {
                if isStarting { ProgressView().controlSize(.small); Text("Criando worktree…") } else { Text("Return para iniciar") }
                Spacer()
                Text("↑↓ projeto · Tab agente · ⌘B worktree · Esc fecha")
            }
            .font(.subheadline).foregroundStyle(.muted).padding(.horizontal, 20).frame(height: 38)
        }
        .onKeyPress(keys: ["b"]) { press in
            guard press.modifiers == .command, repository != nil else { return .ignored }
            usesWorktree.toggle()
            return .handled
        }
        .onAppear { projects = Array(model.recentProjects.prefix(6)) }
    }

    private func move(_ step: Int) { selection = min(max(selection + step, 0), max(projects.count - 1, 0)) }

    private func nextAgent() { agent = agent == .claude ? .codex : agent == .codex ? nil : .claude }

    private func choose() {
        guard let folder = AppModel.chooseFolder() else { return }
        projects.removeAll { $0 == folder }
        projects.insert(folder, at: 0)
        selection = 0
    }

    private func start() {
        guard !isStarting else { return }
        guard let project else { choose(); return }
        guard usesWorktree, let root = repository?.project else { open(project); return }
        (isStarting, error) = (true, nil)
        Task {
            let title = task
            let result = await Task.detached { Git.addWorktree(for: title, project: root) }.value
            isStarting = false
            switch result {
            case .success(let path): open(path)
            case .failure(let failure): error = failure.message
            }
        }
    }

    private func open(_ directory: String) {
        model.closePalette()
        model.newSession(agent: agent, task: task.trimmingCharacters(in: .whitespacesAndNewlines), directory: directory)
    }
}
