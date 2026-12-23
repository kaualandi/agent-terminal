import Core
import SwiftUI

struct FileTree: View {
    @Bindable var files: Files
    @FocusState private var filterFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "line.3.horizontal.decrease").foregroundStyle(.secondary)
                TextField("Filtrar arquivos", text: $files.filter)
                    .textFieldStyle(.plain)
                    .focused($filterFocused)
                    .onExitCommand { files.filter = "" }
                    .onSubmit { if let first = files.nodes.first(where: { !$0.isFolder }) { files.open(first.url) } }
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(.quaternary.opacity(0.6), in: .capsule)
            .padding(.horizontal, 12)
            .padding(.bottom, 6)
            List(files.nodes, selection: $files.selection) { node in
                FileRow(node: node, isOpen: files.expanded.contains(node.path), detail: files.filter.isEmpty ? nil : files.relative(node.url)) { files.toggle(node.path) }
                    .draggable(node.url)
            }
            .contextMenu(forSelectionType: String.self) { paths in
                if let node = files.nodes.first(where: { paths.contains($0.path) }) {
                    if !node.isFolder {
                        Button("Abrir") { files.open(node.url) }
                        Button("Abrir no editor") { files.openInEditor(node.url) }
                    }
                    Button("Mostrar no Finder") { NSWorkspace.shared.activateFileViewerSelecting([node.url]) }
                }
            } primaryAction: { paths in paths.first.map(open) }
            .onKeyPress(.space) { togglePeek() }
            .onKeyPress(.escape) { files.peek == nil ? .ignored : togglePeek() }
            .onKeyPress(.rightArrow) { fold(open: true) }
            .onKeyPress(.leftArrow) { fold(open: false) }
            .overlay { if files.nodes.isEmpty, !files.filter.isEmpty { ContentUnavailableView.search(text: files.filter) } }
        }
        .onChange(of: files.selection) { if files.peek != nil { files.peek = selected.flatMap { $0.isFolder ? nil : $0.url } } }
        .onChange(of: files.focusFilter, initial: true) { if files.focusFilter > 0 { filterFocused = true } }
    }

    private var selected: Files.Node? { files.nodes.first { $0.path == files.selection } }

    private func open(_ path: String) {
        guard let node = files.nodes.first(where: { $0.path == path }) else { return }
        node.isFolder ? files.toggle(path) : files.open(node.url)
    }

    private func togglePeek() -> KeyPress.Result {
        if files.peek != nil { files.peek = nil; return .handled }
        guard let selected, !selected.isFolder else { return .ignored }
        files.peek = selected.url
        return .handled
    }

    private func fold(open: Bool) -> KeyPress.Result {
        guard let selected, selected.isFolder, files.expanded.contains(selected.path) != open else { return .ignored }
        files.toggle(selected.path)
        return .handled
    }
}

private struct FileRow: View {
    let node: Files.Node
    let isOpen: Bool
    let detail: String?
    let toggle: () -> Void

    var body: some View {
        HStack(spacing: 5) {
            if detail == nil {
                Button(isOpen ? "Recolher" : "Expandir", systemImage: isOpen ? "chevron.down" : "chevron.right", action: toggle)
                    .labelStyle(.iconOnly).buttonStyle(.plain).font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                    .frame(width: 12, height: 16)
                    .contentShape(.rect)
                    .opacity(node.isFolder ? 1 : 0)
                    .accessibilityHidden(!node.isFolder)
            }
            Image(systemName: node.isFolder ? "folder" : FileIcon.symbol(node.url)).foregroundStyle(.secondary).frame(width: 16)
            Text(detail ?? node.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 4)
            if let mark = node.mark {
                Text(node.isFolder ? "•" : mark.rawValue).font(.caption).fontWeight(.semibold).foregroundStyle(mark.color).help(mark.title)
            }
        }
        .padding(.leading, CGFloat(node.depth) * 14)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(node.url.lastPathComponent + (node.isFolder ? ", pasta" : ""))
        .accessibilityValue(node.mark?.title ?? "")
    }
}

enum FileIcon {
    static func symbol(_ url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "md", "markdown", "txt", "log": "doc.text"
        case "png", "jpg", "jpeg", "gif", "webp", "heic", "svg": "photo"
        case "pdf": "doc.richtext"
        case "json", "yml", "yaml", "toml", "env": "curlybraces"
        default: "doc"
        }
    }
}

extension GitMark {
    var color: Color {
        switch self {
        case .modified, .renamed: .orange
        case .added, .untracked: .green
        case .deleted, .conflict: .red
        }
    }

    var title: String {
        switch self {
        case .modified: "Modificado"
        case .added: "Adicionado"
        case .deleted: "Apagado"
        case .renamed: "Renomeado"
        case .untracked: "Novo"
        case .conflict: "Em conflito"
        }
    }
}
