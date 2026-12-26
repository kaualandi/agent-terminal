import Foundation

public struct FileDiff: Identifiable, Equatable, Sendable {
    public struct Line: Equatable, Sendable {
        public enum Kind: Sendable { case context, added, removed, header }
        public let kind: Kind
        public let old, new: Int?
        public let text: String
        init(kind: Kind, old: Int?, new: Int?, text: String) { (self.kind, self.old, self.new, self.text) = (kind, old, new, text) }
        public init(header: String) { self.init(kind: .header, old: nil, new: nil, text: header) }
    }

    public let path: String
    public var lines: [Line] = []
    public var isBinary = false
    public var id: String { path }
    public var added: Int { lines.count { $0.kind == .added } }
    public var removed: Int { lines.count { $0.kind == .removed } }

    /// Lê a saída de `git diff`. O caminho vem de `+++` ou, em arquivo apagado, de `---`.
    public static func parse(_ output: String) -> [FileDiff] {
        var files: [FileDiff] = [], old = 0, new = 0, left = (old: 0, new: 0), previous = ""
        func add(_ line: Line) { files[files.count - 1].lines.append(line) }
        // Só `\n` separa linhas: o conteúdo pode ter `\r` e outros separadores Unicode.
        for line in output.split(separator: "\n" as Character, omittingEmptySubsequences: false).flatMap({ $0.split(separator: "\r\n", omittingEmptySubsequences: false) }) {
            let body = String(line.dropFirst())
            if left.old > 0 || left.new > 0, let first = line.first {
                switch first {
                case "+": add(Line(kind: .added, old: nil, new: new, text: body)); new += 1; left.new -= 1
                case "-": add(Line(kind: .removed, old: old, new: nil, text: body)); old += 1; left.old -= 1
                case "\\": break
                default: add(Line(kind: .context, old: old, new: new, text: body)); old += 1; new += 1; left.old -= 1; left.new -= 1
                }
            } else if line.hasPrefix("diff --git ") {
                // Vale para binário, permissão e renomeação, que não têm `+++`.
                files.append(FileDiff(path: line.range(of: " b/", options: .backwards).map { String(line[$0.upperBound...]) } ?? ""))
            } else if line.hasPrefix("--- ") {
                previous = Self.name(line)
            } else if line.hasPrefix("+++ "), !files.isEmpty {
                let path = Self.name(line)
                files[files.count - 1] = FileDiff(path: path.isEmpty ? previous : path)
            } else if line.hasPrefix("Binary files "), !files.isEmpty {
                files[files.count - 1].isBinary = true
            } else if let match = line.firstMatch(of: /^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@/), !files.isEmpty {
                old = Int(match.1)!; new = Int(match.3)!
                left = (match.2.flatMap { Int($0) } ?? 1, match.4.flatMap { Int($0) } ?? 1)
                add(Line(kind: .header, old: nil, new: nil, text: String(line)))
            }
        }
        return files
    }

    private static func name(_ line: Substring) -> String {
        // Nomes com espaço ganham um tab no fim.
        let path = line.dropFirst(4).prefix { $0 != "\t" }
        return path == "/dev/null" ? "" : String(path.dropFirst(2))
    }

    /// Diferença entre dois textos que não estão no repositório.
    public static func between(_ old: String, _ new: String, name: String) -> [FileDiff] {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        guard (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])) != nil,
              (try? Data(old.utf8).write(to: folder.appending(path: "a"))) != nil,
              (try? Data(new.utf8).write(to: folder.appending(path: "b"))) != nil else { return [] }
        let output = Git.run(["diff", "--no-index"] + options + ["--", "a", "b"], in: folder.path).output
        return parse(String(decoding: output, as: UTF8.self)).map { file in
            var renamed = FileDiff(path: name)
            (renamed.lines, renamed.isBinary) = (file.lines, file.isBinary)
            return renamed
        }
    }

    private static let options = ["--no-ext-diff", "--no-textconv", "--no-color", "--src-prefix=a/", "--dst-prefix=b/"]

    /// Alterações desde o último commit, incluindo arquivos novos.
    public static func changes(in root: String) -> [FileDiff] {
        let hasCommits = Git.run(["rev-parse", "--verify", "-q", "HEAD"], in: root).status == 0
        // Sem commits ainda, compara com a árvore vazia.
        let base = hasCommits ? "HEAD" : "4b825dc642cb6eb9a060e54bf8d69288fbee4904"
        var files = parse(String(decoding: Git.run(["diff"] + options + [base, "--"], in: root).output, as: UTF8.self))
        for (path, mark) in Git.status(in: root).sorted(by: { $0.key < $1.key }) where mark == .untracked {
            var file = FileDiff(path: path)
            let url = URL(filePath: root).appending(path: path)
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if size < 1_000_000, let text = (try? Data(contentsOf: url)).flatMap(TextFile.init)?.text {
                var lines = text.split(separator: "\n", omittingEmptySubsequences: false)
                if lines.last == "" { lines.removeLast() }
                file.lines = lines.enumerated().map { Line(kind: .added, old: nil, new: $0 + 1, text: String($1)) }
            } else { file.isBinary = true }
            files.append(file)
        }
        return files
    }
}
