import Foundation

/// Um arquivo de texto aberto para edição. Nunca troca em silêncio o texto da pessoa nem o que está no disco.
public struct OpenFile: Sendable {
    public let url: URL
    public var text: String
    private var file: TextFile
    /// Arquivo de verdade por trás de um link, guardado porque um link quebrado não diz mais o destino.
    private var target: URL
    /// Conteúdo do disco em que a edição se baseia. `nil` se o arquivo sumiu.
    private var base: Data?
    /// O que apareceu no disco enquanto havia edição não salva.
    public private(set) var conflict: Data?

    public enum Failure: LocalizedError {
        case encoding
        public var errorDescription: String? { "O texto tem caracteres que a codificação original do arquivo não aceita." }
    }

    public init?(_ url: URL) {
        guard let data = try? Data(contentsOf: url), let file = TextFile(data) else { return nil }
        (self.url, self.file, base, text, target) = (url, file, data, file.text, url.resolvingSymlinksInPath())
    }

    public var isDirty: Bool { base == nil || !text.utf8.elementsEqual(file.text.utf8) }
    public var theirs: String? { conflict.flatMap(TextFile.init)?.text }

    /// Confere o disco. Devolve `true` se o texto foi recarregado.
    public mutating func refresh() -> Bool {
        let disk = try? Data(contentsOf: url)
        if disk == nil, FileManager.default.fileExists(atPath: url.path) { return false }
        if disk == base { conflict = nil; return false }
        guard let disk else { base = nil; conflict = nil; return false }
        target = url.resolvingSymlinksInPath()
        guard !isDirty, let new = TextFile(disk) else {
            // O outro programa pode ter gravado exatamente o que a pessoa escreveu.
            if file.data(for: text) == disk { accept(disk); return false }
            conflict = disk
            return false
        }
        (file, base, text) = (new, disk, new.text)
        return true
    }

    /// Devolve `false`, sem gravar, se o arquivo mudou no disco desde a última leitura.
    public mutating func save() throws -> Bool {
        guard let data = file.data(for: text) else { throw Failure.encoding }
        _ = refresh()
        guard conflict == nil else { return false }
        try data.write(to: target, options: .atomic)
        accept(data)
        return true
    }

    /// Mantém o texto da pessoa. O disco só muda quando ela salvar.
    public mutating func keepMine() {
        guard let conflict else { return }
        if let new = TextFile(conflict) { file = new }
        base = conflict
        self.conflict = nil
    }

    public mutating func useTheirs() {
        guard let conflict, let new = TextFile(conflict) else { return }
        (file, base, text, self.conflict) = (new, conflict, new.text, nil)
    }

    private mutating func accept(_ data: Data) {
        if let new = TextFile(data) { file = new }
        base = data
        conflict = nil
    }
}
