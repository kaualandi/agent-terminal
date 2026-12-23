import Foundation

/// Projeto e branch de uma pasta, lidos direto do `.git`, sem abrir processo.
public struct Repository: Equatable, Sendable {
    public let root: String
    public let name: String
    public let branch: String?

    public init?(containing directory: String) {
        var folder = URL(filePath: directory).standardizedFileURL
        while !FileManager.default.fileExists(atPath: folder.appending(path: ".git").path) {
            guard folder.path != "/" else { return nil }
            folder.deleteLastPathComponent()
        }
        var metadata = folder.appending(path: ".git")
        var project = folder
        // Worktree: `.git` é um arquivo que aponta para <projeto>/.git/worktrees/<nome>.
        if let text = try? String(contentsOf: metadata, encoding: .utf8) {
            guard text.hasPrefix("gitdir: ") else { return nil }
            let path = text.dropFirst(8).trimmingCharacters(in: .whitespacesAndNewlines)
            metadata = path.hasPrefix("/") ? URL(filePath: path) : folder.appending(path: path).standardizedFileURL
            if let range = metadata.path.range(of: "/.git/worktrees/") { project = URL(filePath: String(metadata.path[..<range.lowerBound])) }
        }
        root = folder.path
        name = project.lastPathComponent
        let head = try? String(contentsOf: metadata.appending(path: "HEAD"), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        branch = head.map { $0.hasPrefix("ref: refs/heads/") ? String($0.dropFirst(16)) : String($0.prefix(7)) }
    }
}
