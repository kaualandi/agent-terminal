import AppKit
import Core
import SwiftUI

/// Rosto do Epicteto na barra de menus. Em AppKit porque o `MenuBarExtra` não separa o clique direito do esquerdo.
@MainActor
final class StatusItem: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private unowned let model: AppModel

    init(model: AppModel) {
        self.model = model
        super.init()
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        update()
    }

    /// Pisca em laranja quando um agente espera resposta. A forma muda junto, para o estado não depender só da cor.
    private func update() {
        let (waiting, isOpen) = withObservationTracking { (model.waiting.count, model.island.pinned != nil) } onChange: { [weak self] in Task { @MainActor in self?.update() } }
        item.button?.image = NSImage(named: waiting == 0 ? "face" : "face-waiting")
        item.button?.setAccessibilityLabel(waiting == 0 ? "Epicteto" : "Epicteto, \(waiting) aguardando")
        // Depois do clique: ao terminar, o botão apaga o próprio destaque.
        DispatchQueue.main.async { [weak self] in self?.item.button?.highlight(isOpen) }
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true || !model.island.isEnabled { showMenu() } else {
            model.island.toggle(on: NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) })
        }
    }

    private func showMenu() {
        let model = model, menu = NSMenu(), modes = NSMenu()
        for mode in Caffeine.Mode.allCases { modes.addItem(MenuItem(mode.title, isOn: model.caffeine.mode == mode) { model.caffeine.mode = mode }) }
        let caffeine = NSMenuItem(title: "Modo cafeína", action: nil, keyEquivalent: "")
        caffeine.submenu = modes
        menu.items = [
            MenuItem("Abrir Epicteto") { model.showApp() },
            MenuItem("Nova sessão…") { model.showApp(); model.show(.newSession) },
            .separator(),
            caffeine,
            MenuItem("Ilha no topo da tela", isOn: model.island.isEnabled) { model.island.isEnabled.toggle() },
            MenuItem("Ajustes…") { Self.openSettings() },
            .separator(),
            MenuItem("Sair do Epicteto") { NSApp.terminate(nil) },
        ]
        // Com um menu fixo, o clique esquerdo também o abriria.
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    /// Fora de uma view, a janela de ajustes do SwiftUI só abre pelo item dela no menu do app.
    private static func openSettings() {
        NSApp.activate()
        guard let menu = NSApp.mainMenu?.items.first?.submenu, let index = menu.items.firstIndex(where: { $0.keyEquivalent == "," }) else { return }
        menu.performActionForItem(at: index)
    }
}

private final class MenuItem: NSMenuItem {
    private let run: () -> Void

    init(_ title: String, isOn: Bool = false, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
        state = isOn ? .on : .off
    }

    @available(*, unavailable) required init(coder: NSCoder) { fatalError() }

    @objc private func fire() { run() }
}
