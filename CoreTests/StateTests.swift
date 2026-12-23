import Foundation
import Testing
@testable import Core

@Suite struct LayoutTests {
    let a = UUID(), b = UUID(), c = UUID()

    @Test func splitsAndRemoves() {
        let layout = PaneLayout.pane(a).splitting(a, axis: .horizontal, adding: b).splitting(b, axis: .vertical, adding: c)
        #expect(layout.panes == [a, b, c])
        #expect(layout.removing(b)?.panes == [a, c])
        #expect(layout.removing(a)?.removing(b) == .pane(c))
        #expect(PaneLayout.pane(a).removing(a) == nil)
    }

    @Test func clampsRatio() {
        guard case .split(let id, _, _, _, _) = PaneLayout.pane(a).splitting(a, axis: .horizontal, adding: b) else { return }
        let layout = PaneLayout.split(id: id, axis: .horizontal, ratio: 0.5, first: .pane(a), second: .pane(b))
        guard case .split(_, _, let ratio, _, _) = layout.resizing(id, to: 5) else { return }
        #expect(ratio == 0.9)
    }
}

@Suite struct SavedStateTests {
    private func file() -> URL { FileManager.default.temporaryDirectory.appending(path: "\(UUID()).json") }

    @Test func survivesRoundTrip() throws {
        let (a, b) = (UUID(), UUID())
        let layout = PaneLayout.split(id: UUID(), axis: .vertical, ratio: 0.3, first: .pane(a), second: .pane(b))
        let session = SavedState.Session(id: UUID(), layout: layout, panes: [.init(id: a, directory: "/tmp/ação"), .init(id: b, directory: "/")], focused: b)
        let state = SavedState(window: CGRect(x: 1, y: 2, width: 900, height: 700), sessions: [session], selected: session.id)
        let file = file()
        try state.save(to: file)
        #expect(SavedState.load(from: file) == state)
    }

    @Test func ignoresBrokenFiles() throws {
        let file = file()
        #expect(SavedState.load(from: file) == SavedState())
        try Data("{".utf8).write(to: file)
        #expect(SavedState.load(from: file) == SavedState())
        let orphan = SavedState.Session(id: UUID(), layout: .pane(UUID()), panes: [], focused: UUID())
        try SavedState(sessions: [orphan]).save(to: file)
        #expect(SavedState.load(from: file).sessions.isEmpty)
    }
}

@Suite struct ProcessTests {
    @Test func includesDetachedDescendants() {
        let table = ProcessTable(entries: [.init(pid: 10, parent: 1, terminal: 5), .init(pid: 11, parent: 10, terminal: 5),
                                           .init(pid: 12, parent: 11, terminal: -1), .init(pid: 13, parent: 1, terminal: 6)])
        #expect(table.processes(on: 5) == [10, 11, 12])
    }

    @Test func readsRealProcess() {
        #expect(ProcessTable.memory(of: getpid()) > 1_000_000)
        #expect(ProcessTable.path(of: getpid()).hasPrefix("/"))
        #expect(ProcessTable.current().entries.contains { $0.pid == getpid() })
    }

    @Test func recognizesAgents() {
        #expect(Agent(executable: "/Users/x/.local/share/claude/versions/2.1.357") == .claude)
        #expect(Agent(executable: "/opt/homebrew/bin/codex") == .codex)
        #expect(Agent(executable: "/bin/zsh") == nil)
    }
}

@Suite struct AgentActivityTests {
    @Test func followsATurn() {
        var activity = AgentActivity.idle
        activity.apply(.promptSubmitted("oi")); #expect(activity == .working)
        activity.apply(.permissionRequested(summary: "rm", tool: "Bash")); #expect(activity == .needsYou("rm"))
        activity.apply(.toolCompleted); #expect(activity == .working)
        activity.apply(.stopped(response: "", pendingTasks: 1)); #expect(activity == .working)
        activity.apply(.stopped(response: "", pendingTasks: 0)); #expect(activity == .finished)
        activity.apply(.waiting("parado")); #expect(activity == .finished)
    }
}

@Suite struct RepositoryTests {
    @Test func readsProjectBranchAndWorktree() throws {
        let base = FileManager.default.temporaryDirectory.appending(path: "\(UUID())").resolvingSymlinksInPath()
        let git = base.appending(path: "loja/.git"), tree = base.appending(path: "copia")
        for folder in [git.appending(path: "worktrees/copia"), base.appending(path: "loja/src/a"), tree] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        try Data("ref: refs/heads/fix/webhook\n".utf8).write(to: git.appending(path: "HEAD"))
        try Data("ref: refs/heads/outra\n".utf8).write(to: git.appending(path: "worktrees/copia/HEAD"))
        try Data("gitdir: \(git.path)/worktrees/copia\n".utf8).write(to: tree.appending(path: ".git"))
        let main = Repository(containing: base.appending(path: "loja/src/a").path)
        #expect(main?.name == "loja" && main?.branch == "fix/webhook")
        let copy = Repository(containing: tree.path)
        #expect(copy?.name == "loja" && copy?.branch == "outra" && copy?.root == tree.path)
    }
}

@Suite struct AgentTitleTests {
    /// Títulos gravados do Claude Code 2.1.357 e do Codex 0.154.0.
    @Test(arguments: [
        ("◐ Conto sobre o mar", true, false, "Conto sobre o mar"),
        ("✳ Conto sobre o mar", false, false, "Conto sobre o mar"),
        ("⠙ Dev", true, false, "Dev"),
        ("⠼ Criar arquivo | Dev", true, false, "Criar arquivo"),
        ("[ ! ] Action Required | Criar arquivo | Dev", false, true, "Criar arquivo"),
        ("Criar arquivo | Dev", false, false, "Criar arquivo"),
        ("", false, false, ""),
    ]) func reads(raw: String, busy: Bool, asking: Bool, name: String) {
        let title = AgentTitle(raw)
        #expect(title.isBusy == busy && title.isAsking == asking && title.name == name)
    }
}
