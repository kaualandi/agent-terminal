import AppKit
import Core

/// Arquivos do projeto em foco: árvore, visualizador e alterações do git.
@MainActor @Observable
final class Files {
    struct Node: Identifiable, Sendable {
        let path: String, isFolder: Bool, depth: Int, mark: GitMark?
        var id: String { path }
        var url: URL { URL(filePath: path) }
    }
    enum Panel: Hashable { case document(URL), changes }

    var showsTree = false { didSet { refresh() } }
    var filter = "" { didSet { refresh() } }
    var focusFilter = 0
    var selection: String?
    var peek: URL?
    private(set) var expanded: Set<String> = []
    private(set) var nodes: [Node] = []
    private(set) var root = NSHomeDirectory()
    private(set) var isRepository = false

    private(set) var documents: [Document] = []
    var panel: Panel? { didSet { refresh() } }
    private(set) var changes: [FileDiff]?

    @ObservationIgnored private var watcher: Watcher?
    @ObservationIgnored private var watched: [String] = []
    @ObservationIgnored private var refreshing: Task<Void, Never>?

    init(restoring saved: SavedState.Files?) {
        guard let saved else { return }
        expanded = Set(saved.expanded)
        documents = saved.open.filter { FileManager.default.fileExists(atPath: $0) }.map { Document(URL(filePath: $0)) }
        panel = documents.first { $0.url.path == saved.selected }.map { .document($0.url) } ?? documents.first.map { .document($0.url) }
    }

    var saved: SavedState.Files {
        .init(open: documents.map(\.url.path), selected: document?.url.path, expanded: expanded.sorted())
    }

    var document: Document? {
        guard case .document(let url) = panel else { return nil }
        return documents.first { $0.url == url }
    }

    /// Documento com o teclado, para ⌘W e ⌘F agirem nele e não no terminal.
    var focusedDocument: Document? { document.flatMap { $0.editor.isFocused || $0.viewer?.isFocused == true ? $0 : nil } }

    func follow(directory: String, repository: Repository?) {
        let new = repository?.root ?? directory
        guard new != root || isRepository != (repository != nil) else { return }
        (root, isRepository, changes, nodes) = (new, repository != nil, nil, [])
        refresh()
    }

    // MARK: Árvore

    func toggle(_ path: String) {
        if expanded.remove(path) == nil { expanded.insert(path) }
        refresh()
    }

    /// Relê só o que está na tela, fora da thread principal. Uma nova chamada substitui a anterior.
    func refresh() {
        for document in documents { document.refresh() }
        watch()
        refreshing?.cancel()
        let (root, expanded, filter, isRepository) = (root, expanded, filter, isRepository)
        let (showsTree, showsChanges) = (showsTree, panel == .changes)
        guard showsTree || showsChanges else { return }
        refreshing = Task {
            async let nodes = showsTree ? Self.read(root: root, expanded: expanded, filter: filter, isRepository: isRepository) : []
            async let changes = showsChanges && isRepository ? Self.changes(in: root) : nil
            let result = await (nodes, changes)
            guard !Task.isCancelled else { return }
            if showsTree { self.nodes = result.0 }
            if showsChanges { self.changes = result.1 ?? [] }
        }
    }

    @concurrent private static func changes(in root: String) async -> [FileDiff]? { FileDiff.changes(in: root) }

    @concurrent private static func read(root: String, expanded: Set<String>, filter: String, isRepository: Bool) async -> [Node] {
        let marks = isRepository ? Git.status(in: root) : [:]
        let query = filter.trimmingCharacters(in: .whitespaces)
        if !query.isEmpty, isRepository {
            return Git.files(in: root).filter { $0.localizedStandardContains(query) }.prefix(500)
                .map { Node(path: root + "/" + $0, isFolder: false, depth: 0, mark: marks[$0]) }
        }
        var touched: Set<String> = []
        for path in marks.keys {
            var folder = path[...]
            while let slash = folder.lastIndex(of: "/") { folder = folder[..<slash]; touched.insert(String(folder)) }
        }
        var nodes: [Node] = []
        func add(_ folder: String, _ depth: Int) {
            let children = ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).filter { $0 != ".git" && $0 != ".DS_Store" }
            let entries = children.map { name -> (String, String, Bool) in
                let path = folder == "/" ? "/" + name : folder + "/" + name
                var isFolder: ObjCBool = false
                return (name, path, FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && isFolder.boolValue)
            }.sorted { $0.2 != $1.2 ? $0.2 : $0.0.localizedStandardCompare($1.0) == .orderedAscending }
            for (_, path, isFolder) in entries {
                let relative = String(path.dropFirst(root.count + 1))
                nodes.append(Node(path: path, isFolder: isFolder, depth: depth, mark: isFolder ? (touched.contains(relative) ? .modified : nil) : marks[relative]))
                if isFolder, expanded.contains(path) { add(path, depth + 1) }
            }
        }
        add(root, 0)
        // Fora de um repositório, o filtro vale só para o que já está aberto: varrer a pasta pessoal pediria permissões.
        return query.isEmpty ? nodes : nodes.filter { ($0.path as NSString).lastPathComponent.localizedStandardContains(query) }
    }

    private func watch() {
        // A pasta pessoal muda o tempo todo, por isso só repositórios e as pastas dos arquivos abertos são vigiados.
        let paths = Set((isRepository ? [root] : []) + documents.map { $0.url.deletingLastPathComponent().path }).sorted()
        guard paths != watched else { return }
        watched = paths
        watcher = paths.isEmpty ? nil : Watcher(paths) { [weak self] in self?.refresh() }
    }

    // MARK: Documentos

    func open(_ url: URL) {
        let url = url.standardizedFileURL
        if !documents.contains(where: { $0.url == url }) { documents.append(Document(url)) }
        peek = nil
        show(url)
    }

    /// A pessoa escolheu este arquivo, então o teclado vai para ele.
    func show(_ url: URL) {
        panel = .document(url)
        document?.editor.focus()
    }

    /// Abrir com o app padrão do tipo executaria um `.command`. O editor de texto padrão nunca executa.
    func openInEditor(_ url: URL) {
        guard let editor = NSWorkspace.shared.urlForApplication(toOpen: .plainText) else { return }
        NSWorkspace.shared.open([url], withApplicationAt: editor, configuration: NSWorkspace.OpenConfiguration())
    }

    func close(_ document: Document) {
        if document.isDirty, !confirm("Fechar “\(document.name)” sem salvar?", "As mudanças feitas aqui serão perdidas.", action: "Fechar sem salvar") { return }
        guard let index = documents.firstIndex(where: { $0 === document }) else { return }
        documents.remove(at: index)
        if panel == .document(document.url) { panel = documents.isEmpty ? nil : .document(documents[min(index, documents.count - 1)].url) }
        refresh()
    }

    func commit(_ paths: [String], message: String) async -> String? {
        let root = root
        let error = await Task.detached { Git.commit(paths, message: message, in: root) }.value
        refresh()
        return error
    }

    /// Caminho como a pessoa o escreveria a partir da pasta do projeto.
    func relative(_ url: URL) -> String { url.path.hasPrefix(root + "/") ? String(url.path.dropFirst(root.count + 1)) : url.path }
}

/// Avisa quando algo muda nestas pastas, já agrupando rajadas.
@MainActor
private final class Watcher {
    nonisolated(unsafe) private var stream: FSEventStreamRef?
    @MainActor private final class Box { let action: @MainActor () -> Void; init(_ action: @escaping @MainActor () -> Void) { self.action = action } }

    init(_ paths: [String], onChange: @escaping @MainActor () -> Void) {
        let info = Unmanaged.passRetained(Box(onChange)).toOpaque()
        var context = FSEventStreamContext(version: 0, info: info, retain: nil, release: { Unmanaged<Box>.fromOpaque($0!).release() }, copyDescription: nil)
        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagNoDefer)
        stream = FSEventStreamCreate(nil, { _, info, _, _, _, _ in
            let box = Unmanaged<Box>.fromOpaque(info!).takeUnretainedValue()
            MainActor.assumeIsolated { box.action() }
        }, &context, paths as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.4, flags)
        guard let stream else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
    }

    deinit {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}
