import AppKit
import GhosttyKit

/// Ponto único de acesso ao libghostty: configuração, laço de eventos e callbacks.
/// Partes adaptadas do app Ghostty (MIT, © Mitchell Hashimoto e colaboradores).
@MainActor
public final class TerminalRuntime {
    public static let shared = TerminalRuntime()

    /// Pede à pessoa para confirmar uma colagem que o Ghostty considerou perigosa.
    public var confirmPaste: (String) -> Bool = { _ in false }

    private(set) var app: ghostty_app_t?
    private var config: ghostty_config_t?

    private init() {}

    public func start(configFile: URL) throws(TerminalError) {
        guard app == nil else { return }
        guard ghostty_init(UInt(CommandLine.argc), CommandLine.unsafeArgv) == GHOSTTY_SUCCESS else { throw .initialization }
        guard let config = Self.load(configFile) else { throw .configuration }

        var runtime = Self.callbacks()
        guard let app = ghostty_app_new(&runtime, config) else { throw .initialization }
        self.app = app
        self.config = config
        ghostty_app_set_focus(app, NSApp.isActive)

        let center = NotificationCenter.default
        for (name, focused) in [(NSApplication.didBecomeActiveNotification, true), (NSApplication.didResignActiveNotification, false)] {
            center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { ghostty_app_set_focus(TerminalRuntime.shared.app!, focused) }
            }
        }
        center.addObserver(forName: NSTextInputContext.keyboardSelectionDidChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { ghostty_app_keyboard_changed(TerminalRuntime.shared.app!) }
        }
    }

    public func reload(configFile: URL) {
        guard let app, let new = Self.load(configFile) else { return }
        ghostty_app_update_config(app, new)
        ghostty_config_free(config)
        config = new
    }

    public func setDark(_ dark: Bool) {
        guard let app else { return }
        ghostty_app_set_color_scheme(app, dark ? GHOSTTY_COLOR_SCHEME_DARK : GHOSTTY_COLOR_SCHEME_LIGHT)
    }

    /// Fora do ator principal de propósito: o Ghostty chama `wakeup` de outras threads.
    /// As demais só chegam durante `ghostty_app_tick`, na principal.
    private nonisolated static func callbacks() -> ghostty_runtime_config_s {
        ghostty_runtime_config_s(
            userdata: nil,
            supports_selection_clipboard: false,
            wakeup_cb: { _ in DispatchQueue.main.async { TerminalRuntime.shared.tick() } },
            action_cb: { _, target, action in
                if action.tag == GHOSTTY_ACTION_RELOAD_CONFIG {
                    nonisolated(unsafe) let surface = target.tag == GHOSTTY_TARGET_SURFACE ? target.target.surface : nil
                    MainActor.assumeIsolated { TerminalRuntime.shared.reapply(to: surface) }
                    return true
                }
                guard target.tag == GHOSTTY_TARGET_SURFACE, let surface = target.target.surface,
                      let userdata = ghostty_surface_userdata(surface) else { return false }
                nonisolated(unsafe) let data = userdata
                return MainActor.assumeIsolated {
                    Unmanaged<TerminalView>.fromOpaque(data).takeUnretainedValue().handle(action)
                }
            },
            read_clipboard_cb: { userdata, _, state, mimes, count, _ in
                nonisolated(unsafe) let (data, state, mimes) = (userdata!, state, mimes)
                return MainActor.assumeIsolated {
                    let view = Unmanaged<TerminalView>.fromOpaque(data).takeUnretainedValue()
                    let wantsText = (0..<count).contains { String(cString: mimes[$0]).hasPrefix("text/plain") }
                    guard wantsText, let text = NSPasteboard.general.terminalText else { return GHOSTTY_CLIPBOARD_READ_UNAVAILABLE }
                    view.completeClipboard(text, state: state, confirmed: false)
                    return GHOSTTY_CLIPBOARD_READ_STARTED
                }
            },
            confirm_read_clipboard_cb: { userdata, confirm, state, request in
                nonisolated(unsafe) let (data, state, confirm) = (userdata!, state, confirm.pointee)
                MainActor.assumeIsolated {
                    let view = Unmanaged<TerminalView>.fromOpaque(data).takeUnretainedValue()
                    let text = confirm.contents.flatMap { content -> String? in
                        guard confirm.contents_len > 0 else { return nil }
                        return String(decoding: UnsafeRawBufferPointer(start: content[0].data, count: content[0].len), as: UTF8.self)
                    }
                    // Só a colagem feita pela pessoa pode ser confirmada. Programas nunca leem a área de transferência.
                    guard request == GHOSTTY_CLIPBOARD_REQUEST_PASTE, let text, TerminalRuntime.shared.confirmPaste(text) else {
                        if let surface = view.surface { ghostty_surface_deny_clipboard_request(surface, state) }
                        return
                    }
                    view.completeClipboard(text, state: state, confirmed: true)
                }
            },
            write_clipboard_cb: { _, _, content, count, confirm in
                guard !confirm else { return }
                for index in 0..<count where String(cString: content[index].mime).hasPrefix("text/plain") {
                    let text = String(decoding: UnsafeRawBufferPointer(start: content[index].data, count: content[index].len), as: UTF8.self)
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                    return
                }
            },
            close_surface_cb: { userdata, _ in
                nonisolated(unsafe) let data = userdata!
                MainActor.assumeIsolated {
                    let view = Unmanaged<TerminalView>.fromOpaque(data).takeUnretainedValue()
                    // Depois do callback: o app vai liberar a superfície que o está chamando.
                    DispatchQueue.main.async { view.onEvent(.exited) }
                }
            }
        )
    }

    /// O Ghostty pede isto ao trocar entre claro e escuro, para reavaliar os temas.
    private func reapply(to surface: ghostty_surface_t?) {
        guard let app, let config else { return }
        if let surface { ghostty_surface_update_config(surface, config) } else { ghostty_app_update_config(app, config) }
    }

    private func tick() {
        if let app { ghostty_app_tick(app) }
    }

    private static func load(_ file: URL) -> ghostty_config_t? {
        guard let config = ghostty_config_new() else { return nil }
        ghostty_config_load_file(config, file.path)
        ghostty_config_finalize(config)
        for index in 0..<ghostty_config_diagnostics_count(config) {
            NSLog("ghostty config: %@", String(cString: ghostty_config_get_diagnostic(config, index).message))
        }
        return config
    }
}

public enum TerminalError: Error { case initialization, configuration }

extension NSPasteboard {
    /// Arquivos copiados no Finder viram caminhos escapados, como nos terminais do sistema.
    public var terminalText: String? {
        if let urls = readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            return urls.map { $0.path.shellEscaped }.joined(separator: " ")
        }
        return string(forType: .string)
    }
}

extension String {
    /// Aspas simples do shell: nada dentro delas é interpretado.
    public var shellEscaped: String {
        let safe = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "/._-+,:@%"))
        if !isEmpty, unicodeScalars.allSatisfy({ safe.contains($0) && $0.isASCII }) { return self }
        return "'" + replacing("'", with: "'\\''") + "'"
    }
}
