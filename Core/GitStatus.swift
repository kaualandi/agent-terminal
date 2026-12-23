import Foundation

public enum GitMark: String, Sendable {
    case modified = "M", added = "A", deleted = "D", renamed = "R", untracked = "U", conflict = "!"
}

public enum Git {
    /// Roda o git sem deixar a configuração do repositório executar programas nem abrir pager ou editor.
    public static func run(_ arguments: [String], in directory: String) -> (status: Int32, output: Data, error: String) {
        let process = Process(), output = Pipe(), error = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        process.executableURL = URL(filePath: "/usr/bin/git")
        process.arguments = ["--no-pager", "--literal-pathspecs", "-c", "core.fsmonitor=false", "-c", "core.quotepath=false"] + arguments
        process.currentDirectoryURL = URL(filePath: directory)
        var environment = ProcessInfo.processInfo.environment
        environment["GIT_OPTIONAL_LOCKS"] = "0"
        environment["GIT_TERMINAL_PROMPT"] = "0"
        environment["GIT_EDITOR"] = "true"
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        FileManager.default.createFile(atPath: error.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: error) }
        process.standardError = try? FileHandle(forWritingTo: error)
        do { try process.run() } catch { return (-1, Data(), error.localizedDescription) }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, data, (try? String(contentsOf: error, encoding: .utf8)) ?? "")
    }

    /// Caminho relativo à raiz do repositório → estado.
    public static func status(in root: String) -> [String: GitMark] {
        parseStatus(run(["status", "--porcelain=v1", "-z", "--untracked-files=all"], in: root).output)
    }

    static func parseStatus(_ data: Data) -> [String: GitMark] {
        var marks: [String: GitMark] = [:]
        var fields = data.split(separator: 0).map { String(decoding: $0, as: UTF8.self) }[...]
        while let field = fields.popFirst() {
            guard field.count > 3 else { continue }
            let code = field.prefix(2), path = String(field.dropFirst(3))
            // Renomeação e cópia trazem o nome antigo no campo seguinte.
            if code.contains("R") || code.contains("C") { _ = fields.popFirst(); marks[path] = .renamed }
            else if code == "??" { marks[path] = .untracked }
            else if code.contains("U") || code == "AA" || code == "DD" { marks[path] = .conflict }
            else if code.contains("D") { marks[path] = .deleted }
            else if code.contains("A") { marks[path] = .added }
            else { marks[path] = .modified }
        }
        return marks
    }

    /// Arquivos do projeto, sem os ignorados.
    public static func files(in root: String) -> [String] {
        run(["ls-files", "-z", "--cached", "--others", "--exclude-standard"], in: root).output
            .split(separator: 0).map { String(decoding: $0, as: UTF8.self) }
    }

    /// Grava um commit só com estes caminhos. Devolve a mensagem de erro do git, se houver.
    public static func commit(_ paths: [String], message: String, in root: String) -> String? {
        for arguments in [["add", "-A", "--"] + paths, ["commit", "-q", "-m", message, "--"] + paths] {
            let result = run(arguments, in: root)
            if result.status != 0 { return result.error.isEmpty ? String(decoding: result.output, as: UTF8.self) : result.error }
        }
        return nil
    }
}
