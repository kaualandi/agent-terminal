import Core
import SwiftUI

/// Markdown desenhado só com texto nativo. Sem HTML, sem scripts e sem rede.
struct MarkdownView: View {
    @Environment(AppModel.self) private var model
    let document: Document
    private var base: URL { document.url }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(Array(MarkdownBlock.parse(document.text).enumerated()), id: \.offset) { block($1) }
            }
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .textSelection(.enabled)
        .environment(\.openURL, OpenURLAction(handler: open))
        .background { ViewerFocus(document: document) }
    }

    @ViewBuilder private func block(_ block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            Text(text).font(.system(size: [24, 19, 16, 14, 13, 13][min(level, 6) - 1], weight: .semibold)).padding(.top, level < 3 ? 8 : 4).accessibilityAddTraits(.isHeader)
        case .paragraph(let text): Text(text).lineSpacing(4)
        case .item(let depth, let marker, let text):
            HStack(alignment: .firstTextBaseline, spacing: 8) { Text(marker).foregroundStyle(.muted); Text(text).lineSpacing(3) }.padding(.leading, CGFloat(depth) * 18)
        case .quote(let text):
            Text(text).foregroundStyle(.muted).padding(.leading, 12).overlay(alignment: .leading) { Capsule().fill(.quaternary).frame(width: 3) }
        case .code(let code):
            ScrollView(.horizontal) { Text(code).font(.code(12)).lineSpacing(3).padding(12) }
                .frame(maxWidth: .infinity, alignment: .leading).background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
        case .table(let rows):
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 7) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    GridRow { ForEach(Array(row.enumerated()), id: \.offset) { Text($1).fontWeight(index == 0 ? .semibold : .regular) } }
                    if index < rows.count - 1 { Divider() }
                }
            }
        case .image(let source, let alt):
            if let url = local(source), let image = NSImage(contentsOf: url) {
                Image(nsImage: image).resizable().scaledToFit().frame(maxWidth: min(image.size.width, 480), alignment: .leading).accessibilityLabel(alt)
            } else {
                Label("Imagem não carregada: \(source)", image: "image").font(.subheadline).foregroundStyle(.muted)
            }
        case .rule: Divider()
        }
    }

    /// Só caminho relativo e dentro do projeto. Um endereço absoluto ou de rede nunca é lido.
    private func local(_ source: String) -> URL? {
        guard !source.hasPrefix("/"), URL(string: source)?.scheme == nil else { return nil }
        let path = source.removingPercentEncoding ?? source
        let url = base.deletingLastPathComponent().appending(path: path.prefix { $0 != "#" }).resolvingSymlinksInPath()
        let root = URL(filePath: model.files.root).resolvingSymlinksInPath().path
        return url.path.hasPrefix(root + "/") && FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    private func open(_ url: URL) -> OpenURLAction.Result {
        if ["http", "https", "mailto"].contains(url.scheme) { return .systemAction }
        if let file = local(url.relativeString) { model.files.open(file) }
        return .handled
    }
}

/// Teclado do documento desenhado. O SwiftUI não entrega teclas quando o foco está em um texto só selecionável.
private struct ViewerFocus: NSViewRepresentable {
    let document: Document
    func makeNSView(context: Context) -> ViewerFocusView { ViewerFocusView(document) }
    func updateNSView(_ view: ViewerFocusView, context: Context) {}
}

final class ViewerFocusView: NSView {
    private let document: Document
    private var monitor: Any?

    init(_ document: Document) {
        self.document = document
        super.init(frame: .zero)
        document.viewer = self
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// O teclado está nesta view ou em um texto do documento, que fica dentro da área dela.
    var isFocused: Bool {
        guard let view = window?.firstResponder as? NSView else { return false }
        let left = convert(view.bounds, from: view).minX
        return view === self || (left >= bounds.minX && left < bounds.maxX)
    }
    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        guard let window else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .keyDown]) { [weak self] event in
            guard let self, event.window === self.window else { return event }
            if event.type == .leftMouseDown { self.clicked(event); return event }
            guard self.isFocused, event.charactersIgnoringModifiers == "c", [.command, .control].contains(event.modifierFlags.intersection([.command, .control, .option, .shift])) else { return event }
            self.copySelectionOrAll()
            return nil
        }
        if document.editor.takeFocusRequest() { window.makeFirstResponder(self) }
    }

    private func clicked(_ event: NSEvent) {
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        // Depois do clique, o teclado vai para o texto clicado ou, fora de texto, vem para cá.
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.window else { return }
            let hit = window.contentView?.superview?.hitTest(event.locationInWindow)
            let target = hit?.acceptsFirstResponder == true ? hit : self
            if window.firstResponder !== target { window.makeFirstResponder(target) }
        }
    }

    private func copySelectionOrAll() {
        let before = NSPasteboard.general.changeCount
        window?.firstResponder?.tryToPerform(#selector(copy(_:)), with: nil)
        if NSPasteboard.general.changeCount == before { copy(nil) }
    }

    @objc func copy(_ sender: Any?) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(document.text, forType: .string)
    }
}
