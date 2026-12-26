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
                .navigationTitle(model.selected?.focused.title ?? "Epicteto")
                .navigationSubtitle(subtitle)
                .toolbar { toolbar }
                .inspector(isPresented: showsPanel) {
                    FilePanel(files: model.files).inspectorColumnWidth(min: 360, ideal: 520, max: 900)
                }
        }
        .overlay { if let url = model.files.peek { PeekView(url: url, files: model.files) } }
        .overlay { if let palette = model.palette { Palette(kind: palette).id(palette) } }
        .onChange(of: model.selected?.focused.directory, initial: true) { followProject() }
        .onChange(of: model.selected?.focused.repository) { followProject() }
        .frame(minWidth: 760, minHeight: 480)
        .background(WindowFrame(frame: Bindable(model).windowFrame))
        .onChange(of: scheme, initial: true) { applyTheme() }
        .onChange(of: model.panes.map(\.id)) { applyTheme() }
    }

    @ViewBuilder private var detail: some View {
        if let session = model.selected {
            // Sem o contêiner, o `id` recriaria também a barra, e ela não viajaria entre abas.
            ZStack { PaneTree(session: session, layout: session.layout).id(session.id) }
                .overlayPreferenceValue(FooterSlots.self) { FooterLayer(pane: session.focused, slots: $0) }
        } else {
            VStack(spacing: 10) {
                Text("Abra um projeto para começar").font(.title2).fontWeight(.semibold)
                Text("Rode comandos e agentes lado a lado, cada um na sua sessão.").foregroundStyle(.muted)
                Button("Abrir projeto") { model.openProject() }.buttonStyle(.borderedProminent).controlSize(.large).padding(.top, 8)
                Text("Ou arraste uma pasta do Finder para cá.").font(.subheadline).foregroundStyle(.muted)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.rect)
            .dropDestination(for: URL.self) { urls, _ in
                let folders = urls.filter(\.hasDirectoryPath)
                for folder in folders { model.open(project: folder.path) }
                return !folders.isEmpty
            }
        }
    }

    private var showsPanel: Binding<Bool> {
        Binding { model.files.panel != nil } set: { if !$0 { model.files.panel = nil } }
    }

    private func followProject() {
        guard let pane = model.selected?.focused else { return }
        model.files.follow(directory: pane.directory, repository: pane.repository)
        if let project = pane.repository?.project { model.remember(project) }
    }

    private var subtitle: String {
        guard let pane = model.selected?.focused else { return "" }
        return [pane.project, pane.remote == nil ? pane.repository?.branch : nil].compactMap(\.self).joined(separator: " · ")
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if let remote = model.selected?.focused.remote {
            ToolbarItem { ServerSeal(remote: remote, isInToolbar: true) }
            ToolbarSpacer(.fixed)
        }
        if !model.waiting.isEmpty {
            ToolbarItem {
                Button { model.showWaiting() } label: {
                    Label("\(model.waiting.count) aguardando", image: "front_hand")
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
            Menu {
                Button("Dividir à direita", image: .splitscreenRight) { model.split(.horizontal) }
                Button("Dividir abaixo", image: .splitscreenBottom) { model.split(.vertical) }
            } label: {
                Label { Text("Dividir painel") } icon: { Image("splitscreen_right", label: Text("Dividir painel")) }
            } primaryAction: { model.split(.horizontal) }
            .menuIndicator(.hidden)
            .help("Dividir painel (⌘D)")
        }
        ToolbarSpacer(.fixed)
        ToolbarItem {
            Button("Buscar na sessão", image: .search) { model.selected?.focused.search = .init() }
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
