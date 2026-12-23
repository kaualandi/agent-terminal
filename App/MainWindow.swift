import SwiftUI
import Terminal

struct MainWindow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        NavigationSplitView {
            Sidebar().navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 380)
        } detail: {
            detail
                .background(Color.terminal, ignoresSafeAreaEdges: .all)
                .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
                .navigationTitle(model.selected?.focused.title ?? "Agent Terminal")
                .navigationSubtitle(subtitle)
                .toolbar { toolbar }
                .inspector(isPresented: showsPanel) {
                    FilePanel(files: model.files).inspectorColumnWidth(min: 360, ideal: 520, max: 900)
                }
        }
        .overlay { if let url = model.files.peek { PeekView(url: url, files: model.files) } }
        .onChange(of: model.selected?.focused.directory, initial: true) { followProject() }
        .onChange(of: model.selected?.focused.repository) { followProject() }
        .frame(minWidth: 760, minHeight: 480)
        .background(WindowFrame(frame: Bindable(model).windowFrame))
        .onChange(of: scheme, initial: true) { applyTheme() }
        .onChange(of: model.panes.map(\.id)) { applyTheme() }
    }

    @ViewBuilder private var detail: some View {
        if let session = model.selected {
            PaneTree(session: session, layout: session.layout).id(session.id)
        } else {
            ContentUnavailableView {
                Label("Nenhuma sessão", systemImage: "terminal")
            } actions: {
                Button("Nova aba") { model.newTab() }
            }
        }
    }

    private var showsPanel: Binding<Bool> {
        Binding { model.files.panel != nil } set: { if !$0 { model.files.panel = nil } }
    }

    private func followProject() {
        guard let pane = model.selected?.focused else { return }
        model.files.follow(directory: pane.directory, repository: pane.repository)
    }

    private var subtitle: String {
        guard let pane = model.selected?.focused else { return "" }
        return [pane.project, pane.repository?.branch].compactMap(\.self).joined(separator: " · ")
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if let remote = model.selected?.focused.remote {
            ToolbarItem { ServerSeal(remote: remote) }
            ToolbarSpacer(.fixed)
        }
        if !model.waiting.isEmpty {
            ToolbarItem {
                Button { model.showWaiting() } label: {
                    Label("\(model.waiting.count) aguardando", systemImage: "exclamationmark.circle.fill")
                        .labelStyle(.titleAndIcon)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .orange)
                }
                .help("Ir para quem está aguardando (⌘⇧A)")
            }
            ToolbarSpacer(.fixed)
        }
        ToolbarItem { CaffeineButton() }
        ToolbarSpacer(.fixed)
        ToolbarItem {
            Menu("Dividir painel", systemImage: "rectangle.split.2x1") {
                Button("Dividir à direita", systemImage: "rectangle.split.2x1") { model.split(.horizontal) }
                Button("Dividir abaixo", systemImage: "rectangle.split.1x2") { model.split(.vertical) }
            } primaryAction: { model.split(.horizontal) }
            .menuIndicator(.hidden)
            .help("Dividir painel (⌘D)")
        }
        ToolbarSpacer(.fixed)
        ToolbarItem {
            Button("Buscar na sessão", systemImage: "magnifyingglass") { model.selected?.focused.search = .init() }
                .help("Buscar na sessão (⌘F)")
        }
    }

    private func applyTheme() {
        TerminalRuntime.shared.setDark(scheme == .dark)
        for pane in model.panes { pane.terminal.setDark(scheme == .dark) }
    }
}

extension Color {
    /// Mesmo fundo dos temas em `Resources/themes`.
    static let terminal = Color(nsColor: NSColor(name: nil) {
        $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(srgbRed: 0x1c / 255, green: 0x1c / 255, blue: 0x1e / 255, alpha: 1) : .white
    })
}

/// Aplica a posição salva quando a janela aparece e informa cada mudança.
private struct WindowFrame: NSViewRepresentable {
    @Binding var frame: CGRect?

    func makeNSView(context: Context) -> Reader { Reader() }
    func updateNSView(_ view: Reader, context: Context) { view.binding = $frame }

    final class Reader: NSView {
        var binding: Binding<CGRect?>?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            // No próximo ciclo: o SwiftUI ainda vai posicionar a janela neste.
            DispatchQueue.main.async { [self] in
                if let saved = binding?.wrappedValue, NSScreen.screens.contains(where: { $0.visibleFrame.intersects(saved.insetBy(dx: 40, dy: 40)) }) {
                    window.setFrame(saved, display: true)
                }
                binding?.wrappedValue = window.frame
                for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
                    NotificationCenter.default.addObserver(self, selector: #selector(changed), name: name, object: window)
                }
            }
        }

        @objc private func changed() {
            if let window, !window.styleMask.contains(.fullScreen) { binding?.wrappedValue = window.frame }
        }
    }
}
