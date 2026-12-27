import AppKit
import Core
import SwiftUI

/// O que a ilha mostra e as decisões tomadas nela.
@MainActor @Observable
final class Island {
    /// Um pedido por vez. Sem conexão, o agente só pode ser respondido no terminal.
    struct Item: Identifiable {
        let pane: Pane
        let connection: PermissionServer.Connection?
        var id: UUID { connection?.id ?? pane.id }
    }
    enum Content: Equatable { case resting, working, list, waiting, installed, finished(UUID) }

    var isEnabled = UserDefaults.standard.object(forKey: "island") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: "island")
            if isEnabled { server.start() } else { server.stop() }
            place()
        }
    }
    var isExpanded = false
    /// Aberta pelo ícone da barra de menus: fica aberta quando o cursor sai.
    private(set) var pinned: Content?
    private var pinnedScreen: NSScreen?
    var position = 0
    private var connections: [PermissionServer.Connection] = []
    private var dismissed: Set<UUID> = []
    private var finished: UUID?
    private(set) var notch: CGSize?
    /// Disco do instalador ainda montado depois de copiar o app para Aplicativos.
    private(set) var installer: URL?
    private(set) var installerError: String?
    @ObservationIgnored private unowned let model: AppModel
    @ObservationIgnored private let server = PermissionServer()
    @ObservationIgnored private var panel: NSPanel?
    @ObservationIgnored private var expiry: Task<Void, Never>?
    @ObservationIgnored private var outsideClicks: [Any?] = []

    init(model: AppModel) { self.model = model }

    func start() {
        server.onRequest = { [weak self] in self?.receive($0) }
        server.onClose = { [weak self] closed in self?.connections.removeAll { $0.id == closed.id } }
        if isEnabled { server.start() }
        installer = Self.mountedInstaller()
        let panel = IslandPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar + 1
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.title = "Ilha do Epicteto"
        let content = NSHostingView(rootView: IslandView(island: self).environment(model))
        content.sizingOptions = []
        panel.contentView = content
        self.panel = panel
        place()
        for name in [NSApplication.didChangeScreenParametersNotification, NSApplication.didBecomeActiveNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.place(); self?.releaseWatched() }
            }
        }
    }

    /// A janela tem tamanho fixo e fundo transparente. O macOS entrega ao app de baixo os cliques fora da parte preta.
    private func place() {
        guard let panel else { return }
        guard isEnabled, let screen = NSScreen.screens.first(where: { $0 == pinnedScreen }) ?? NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.screens.first else { panel.orderOut(nil); return }
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea, screen.safeAreaInsets.top > 0 {
            notch = CGSize(width: right.minX - left.maxX, height: screen.safeAreaInsets.top)
        } else { notch = nil }
        let size = CGSize(width: 560, height: 560)
        let top = notch == nil ? screen.visibleFrame.maxY - 6 : screen.frame.maxY
        panel.setFrame(CGRect(x: screen.frame.midX - size.width / 2, y: top - size.height, width: size.width, height: size.height), display: true)
        // Mostra sem ativar o app nem tomar o teclado.
        panel.orderFrontRegardless()
    }

    // MARK: Conteúdo

    var agents: [Pane] { model.panes.filter { $0.agent != nil } }

    var items: [Item] {
        model.waiting.flatMap { pane in
            let own = connections.filter { $0.terminal == pane.terminalDevice }
            return own.isEmpty ? [Item(pane: pane, connection: nil)] : own.map { Item(pane: pane, connection: $0) }
        }
    }

    var content: Content {
        if let pinned, pinned == .list || !items.isEmpty { return pinned }
        if isExpanded { return .list }
        if items.contains(where: { !dismissed.contains($0.id) && !model.isWatching($0.pane) }) { return .waiting }
        if installer != nil { return .installed }
        if let finished { return .finished(finished) }
        return model.working.isEmpty && model.waiting.isEmpty ? .resting : .working
    }

    func pane(_ id: UUID) -> Pane? { model.panes.first { $0.id == id } }

    // MARK: Ícone da barra de menus

    /// Mostra o pedido pendente, mesmo já dispensado, ou a lista de agentes. Aberta, fecha.
    func toggle(on screen: NSScreen?) {
        if content == .list { return collapse() }
        guard content == .resting || content == .working else { return dismiss() }
        dismissed = []
        position = 0
        pinned = items.isEmpty ? .list : .waiting
        pinnedScreen = screen
        place()
        guard pinned == .list else { return }
        outsideClicks = [
            NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in MainActor.assumeIsolated { self?.collapse() } },
            // Só as janelas do app: o próprio ícone e o menu da cafeína também passam por aqui.
            NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
                if event.window?.canBecomeMain == true { self?.collapse() }
                return event
            },
        ]
    }

    /// Fecha a lista e volta para a tela de sempre, sem dispensar pedidos.
    func collapse() {
        isExpanded = false
        pinned = nil
        outsideClicks.compactMap(\.self).forEach(NSEvent.removeMonitor)
        outsideClicks = []
        if pinnedScreen != nil { pinnedScreen = nil; place() }
    }

    // MARK: Eventos

    private func receive(_ connection: PermissionServer.Connection) {
        guard isEnabled, let pane = model.panes.first(where: { $0.terminalDevice != nil && $0.terminalDevice == connection.terminal }), !model.isWatching(pane) else {
            server.answer(.pass, to: connection)
            return
        }
        connections.append(connection)
        pane.asked(connection.request!)
    }

    /// Chamado a cada mudança de estado de um painel.
    func update(_ pane: Pane) {
        if pane.waitingSince == nil { release(pane); dismissed.remove(pane.id) }
        if case .finished = pane.activity, !model.isWatching(pane) { show(finished: pane) } else if finished == pane.id { finished = nil }
    }

    private func show(finished pane: Pane) {
        finished = pane.id
        expiry?.cancel()
        expiry = Task { [weak self] in
            repeat { try? await Task.sleep(for: .seconds(8)) } while !Task.isCancelled && self?.panel?.isKeyWindow == true
            if !Task.isCancelled { self?.finished = nil }
        }
    }

    /// Quem está olhando a sessão responde nela. O Codex só pergunta no terminal depois que o hook sai.
    func releaseWatched() { for pane in model.panes where model.isWatching(pane) { release(pane) } }

    private func release(_ pane: Pane) {
        for connection in connections where connection.terminal == pane.terminalDevice { server.answer(.pass, to: connection) }
    }

    // MARK: Ações, sempre por clique

    func decide(_ decision: PermissionRequest.Decision, _ item: Item) {
        guard let connection = item.connection, server.answer(decision, to: connection) else { return }
        item.pane.answered()
        position = 0
    }

    func dismiss() {
        dismissed = Set(items.map(\.id))
        finished = nil
        collapse()
    }

    func ejectInstaller() {
        guard let installer else { return }
        Task {
            do {
                try await Task.detached { try NSWorkspace.shared.unmountAndEjectDevice(at: installer) }.value
                self.installer = nil
            } catch { installerError = error.localizedDescription }
        }
    }

    func dismissInstaller() { installer = nil }

    /// Só quando o app já roda de Aplicativos e o mesmo app está num disco somente leitura, como o do DMG.
    private static func mountedInstaller() -> URL? {
        let app = Bundle.main.bundleURL
        guard app.path.hasPrefix("/Applications/") else { return nil }
        return FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeIsReadOnlyKey], options: .skipHiddenVolumes)?.first { volume in
            (try? volume.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly) == true
                && Bundle(url: volume.appending(path: app.lastPathComponent))?.bundleIdentifier == Bundle.main.bundleIdentifier
        }
    }

    func open(_ pane: Pane) {
        finished = nil
        collapse()
        model.reveal(pane.id)
        release(pane)
    }

    func reply(_ text: String, to pane: Pane) {
        pane.reply(text)
        finished = nil
        panel?.resignKey()
    }
}

/// Só o campo de resposta pede o teclado, e só quando a pessoa clica nele.
private final class IslandPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    // O macOS empurraria a janela para baixo da barra de menus.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private extension NSWindow.Level {
    static func + (level: NSWindow.Level, step: Int) -> NSWindow.Level { .init(rawValue: level.rawValue + step) }
}
