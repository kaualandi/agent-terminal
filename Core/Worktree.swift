import Foundation

extension Git {
    /// Cria uma worktree ao lado do projeto, com branch própria a partir do commit atual. A pasta do projeto não muda.
    public static func addWorktree(for title: String, project: String) -> Result<String, WorktreeError> {
        let base = branchName(title), folder = project + "-worktrees"
        let taken = Set(Repository(containing: project)?.branches ?? [])
        // Uma branch `a` impede criar `a/b`, mas aqui os nomes nunca têm barra.
        let name = ([base] + (2...99).map { "\(base)-\($0)" }).first { !taken.contains($0) && !FileManager.default.fileExists(atPath: folder + "/" + $0) }
        guard let name else { return .failure(.init(message: "Já existem worktrees demais com este nome.")) }
        let path = folder + "/" + name
        let result = run(["worktree", "add", "-q", "-b", name, "--", path], in: project)
        guard result.status == 0 else { return .failure(.init(message: result.error.trimmingCharacters(in: .whitespacesAndNewlines))) }
        return .success(path)
    }

    public struct WorktreeError: Error { public let message: String }

    /// "Corrigir bug no login" vira `corrigir-bug-no-login`.
    static func branchName(_ title: String) -> String {
        let plain = title.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        let words = plain.split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
        var name = ""
        for word in words where name.count + word.count < 48 { name += (name.isEmpty ? "" : "-") + word }
        return name.isEmpty ? "sessao" : name
    }
}
