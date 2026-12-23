import Foundation
import Testing
@testable import Core

@Suite struct WorktreeTests {
    @Test(arguments: [("Corrigir bug no login", "corrigir-bug-no-login"), ("Ação: 100% pronta!", "acao-100-pronta"), ("--force", "force"), ("  ", "sessao"), ("日本", "sessao")])
    func namesTheBranch(_ title: String, _ name: String) { #expect(Git.branchName(title) == name) }

    @Test func createsBesideTheProject() throws {
        let base = FileManager.default.temporaryDirectory.appending(path: "\(UUID())").path, project = base + "/loja"
        try FileManager.default.createDirectory(atPath: project, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: base) }
        guard case .failure = Git.addWorktree(for: "x", project: project) else { Issue.record("fora de um repositório, precisa falhar"); return }
        _ = Git.run(["init", "-q", "-b", "main"], in: project)
        _ = Git.run(["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "--allow-empty", "-m", "a"], in: project)
        let first = try Git.addWorktree(for: "Corrigir login", project: project).get()
        let second = try Git.addWorktree(for: "Corrigir login", project: project).get()
        #expect(first == project + "-worktrees/corrigir-login" && second == first + "-2")
        let repository = try #require(Repository(containing: first))
        #expect(repository.branch == "corrigir-login" && repository.name == "loja")
        #expect(URL(filePath: repository.project).resolvingSymlinksInPath() == URL(filePath: project).resolvingSymlinksInPath())
        #expect(Repository(containing: project)?.branch == "main")
    }
}
