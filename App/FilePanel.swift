import Core
import QuickLookUI
import SwiftUI

/// Painel à direita do terminal: arquivos abertos ou alterações.
struct FilePanel: View {
    @Bindable var files: Files

    var body: some View {
        VStack(spacing: 0) {
            if files.panel == .changes { ChangesView(files: files) } else if let document = files.document {
                if files.documents.count > 1 { tabs }
                DocumentView(document: document, files: files).id(document.id)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.terminal)
    }

    private var tabs: some View {
        ScrollViewReader { scroll in ScrollView(.horizontal) {
            HStack(spacing: 4) {
                ForEach(files.documents) { document in
                    let isActive = files.panel == .document(document.url)
                    HStack(spacing: 6) {
                        Button { files.show(document.url) } label: {
                            HStack(spacing: 5) {
                                if document.isDirty { Circle().frame(width: 6, height: 6).accessibilityLabel("Não salvo") }
                                Text(document.name).fontWeight(isActive ? .semibold : .regular)
                            }
                        }
                        Button("Fechar \(document.name)", systemImage: "xmark") { files.close(document) }
                            .labelStyle(.iconOnly).font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .background(isActive ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: .capsule)
                    .id(document.url)
                }
            }
            .padding(.horizontal, 12)
        }
        .scrollIndicators(.hidden)
        .onChange(of: files.document?.url, initial: true) { scroll.scrollTo(files.document?.url) }
        }
        .padding(.top, 8)
    }
}

private struct DocumentView: View {
    @Environment(AppModel.self) private var model
    @Bindable var document: Document
    let files: Files

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if document.hasConflict { conflict }
            content
        }
        .onChange(of: document.isEditing) { if document.isEditing { document.editor.focus() } }
        .alert("Não foi possível salvar", isPresented: .constant(document.error != nil)) { Button("OK") { document.error = nil } } message: { Text(document.error ?? "") }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: FileIcon.symbol(document.url)).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(document.name).fontWeight(.semibold)
                Text(files.relative(document.url)).font(.subheadline).foregroundStyle(.secondary).truncationMode(.head)
            }
            .lineLimit(1)
            Spacer(minLength: 8)
            if document.isMarkdown {
                Picker("Modo", selection: $document.isEditing) { Text("Visualizar").tag(false); Text("Editar").tag(true) }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            if document.isDirty { Button("Salvar") { document.save() }.help("Salvar (⌘S)") }
            Menu("Mais ações", systemImage: "ellipsis") {
                Button("Abrir no editor") { files.openInEditor(document.url) }
                Button("Mostrar no Finder") { NSWorkspace.shared.activateFileViewerSelecting([document.url]) }
                Button("Enviar ao Claude") { model.sendToAgent(files.relative(document.url) + " ") }.disabled(!model.canSendToAgent)
            }
            .labelStyle(.iconOnly).menuIndicator(.hidden).buttonStyle(.borderless).fixedSize()
            Button("Fechar arquivo", systemImage: "xmark") { files.close(document) }.labelStyle(.iconOnly).buttonStyle(.borderless)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    @ViewBuilder private var content: some View {
        if let comparison = document.comparison {
            DiffView(lines: comparison.flatMap(\.lines))
        } else {
            switch document.content {
            case .text where document.isEditing: EditorHost(editor: document.editor).overlay(alignment: .topTrailing) { sendSelection }
            case .text: MarkdownView(text: document.text, base: document.url)
            case .excerpt(let text, let isWhole):
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(text.split(separator: "\n", omittingEmptySubsequences: false).enumerated()), id: \.offset) { Text($1.isEmpty ? " " : $1).lineLimit(20) }
                    }
                    .font(.custom("Fira Code", size: 13)).padding(14).frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack {
                    Text("Arquivo grande, somente leitura").foregroundStyle(.secondary)
                    Spacer()
                    if !isWhole { Button("Mostrar mais") { document.readMore() } }
                }
                .padding(12)
            case .other: QuickLook(url: document.url)
            }
        }
    }

    @ViewBuilder private var sendSelection: some View {
        if let selection = document.editor.selection, model.canSendToAgent {
            Button("Enviar ao Claude", systemImage: "sparkle") {
                let lines = selection.lines, place = files.relative(document.url) + ":" + (lines.count == 1 ? "\(lines.lowerBound)" : "\(lines.lowerBound)-\(lines.upperBound)")
                model.sendToAgent("\(place)\n\(document.editor.selectedText)\n")
            }
            .buttonStyle(.glass)
            .padding(.trailing, 16)
            .offset(y: max(8, selection.y + 4))
        }
    }

    private var conflict: some View {
        let author = model.workingAgent
        return VStack(alignment: .leading, spacing: 8) {
            Label(author.map { "O \($0) alterou este arquivo" } ?? "Este arquivo mudou no disco", systemImage: "exclamationmark.triangle.fill")
                .symbolRenderingMode(.multicolor).fontWeight(.medium)
            HStack {
                Button(document.comparison == nil ? "Comparar" : "Voltar ao texto") { document.toggleComparison() }.buttonStyle(.borderedProminent)
                Button("Manter a minha versão") { document.keepMine() }
                Button(author.map { "Usar a do \($0)" } ?? "Usar a do disco") { document.useTheirs() }
            }
            .controlSize(.small)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.orange.opacity(0.14))
    }
}

/// Prévia nativa do macOS para o que não é texto.
struct QuickLook: NSViewRepresentable {
    let url: URL
    func makeNSView(context: Context) -> QLPreviewView { QLPreviewView(frame: .zero, style: .normal)! }
    func updateNSView(_ view: QLPreviewView, context: Context) {
        if view.previewItem?.previewItemURL != url { view.previewItem = url as NSURL }
    }
    static func dismantleNSView(_ view: QLPreviewView, coordinator: ()) { view.close() }
}

/// Espiada com a barra de espaço, sem abrir aba.
struct PeekView: View {
    let url: URL
    let files: Files

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(url.lastPathComponent).fontWeight(.semibold).lineLimit(1)
                    Text(details).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Abrir no painel") { files.open(url) }
                Button("Fechar", systemImage: "xmark") { files.peek = nil }.labelStyle(.iconOnly).buttonStyle(.borderless)
            }
            .padding(14)
            // Texto não passa pelo Quick Look, que renderizaria HTML.
            if let excerpt {
                ScrollView { Text(excerpt).font(.custom("Fira Code", size: 12)).textSelection(.enabled).padding(14).frame(maxWidth: .infinity, alignment: .leading) }
                    .background(Color.terminal)
            } else { QuickLook(url: url).background(Color.terminal) }
        }
        .frame(width: 640, height: 460)
        .glassEffect(in: .rect(cornerRadius: 22))
        .clipShape(.rect(cornerRadius: 22))
        .shadow(radius: 30, y: 10)
    }

    private var excerpt: String? {
        guard let handle = try? FileHandle(forReadingFrom: url), let data = try? handle.read(upToCount: 65_536), !data.prefix(8192).contains(0) else { return nil }
        let text = String(decoding: data, as: UTF8.self)
        // Muitos bytes inválidos indicam binário sem zeros, como alguns PDFs.
        return url.pathExtension.lowercased() == "pdf" || text.unicodeScalars.count(where: { $0 == "\u{FFFD}" }) > 8 ? nil : text
    }

    private var details: String {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file) } ?? ""
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let values = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = values[kCGImagePropertyPixelWidth] as? Int, let height = values[kCGImagePropertyPixelHeight] as? Int else { return size }
        return "\(width) × \(height), \(size)"
    }
}
