import AppKit
import GhosttyKit

public enum TerminalEvent {
    case title(String)
    case directory(String)
    /// OSC 777 / OSC 9. Conteúdo não confiável: qualquer programa pode emitir.
    case message(title: String, body: String)
    case commandFinished(exitCode: Int?, duration: Duration)
    case searchTotal(Int?)
    case searchSelected(Int?)
    case openURL(String)
    case focused
    /// Return, Esc ou um número: o que responde a um pedido do agente.
    case answerKey
    /// Arquivos sobre o terminal, prestes a ser soltos.
    case dropTarget(Bool)
    case bell
    case exited
}

/// Uma superfície do Ghostty: um shell, um pseudoterminal e a renderização na GPU.
@MainActor
public final class TerminalView: NSView {
    public var onEvent: (TerminalEvent) -> Void = { _ in }
    /// Conversão de arquivos soltos sobre o terminal em texto. `nil` recusa.
    public var onDrop: (([URL]) -> Bool)?
    /// Chamado antes de digitar ou colar. Se devolver `true`, o app moveu o foco e o evento vai para o novo dono.
    public var onRedirectInput: () -> Bool = { false }

    nonisolated(unsafe) private(set) var surface: ghostty_surface_t?
    private var markedText = ""
    private var keyText: [String]?
    private var redispatched: TimeInterval?
    private var cursor = NSCursor.iBeam
    private var monitor: Any?
    private var frames: NSKeyValueObservation?
    /// Teclas que chegaram antes de a entrada ganhar o foco.
    private var redirected: [NSEvent] = []
    /// O shell está parado no prompt, que é uma linha vazia e não conta como conteúdo.
    public var isAtPrompt = false { didSet { if isAtPrompt != oldValue { anchor() } } }

    public init(directory: String?, command: String? = nil, environment: [String: String] = [:]) {
        super.init(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        guard let app = TerminalRuntime.shared.app else { return }
        var config = ghostty_surface_config_new()
        config.platform_tag = GHOSTTY_PLATFORM_MACOS
        config.platform.macos.nsview = Unmanaged.passUnretained(self).toOpaque()
        config.userdata = Unmanaged.passUnretained(self).toOpaque()
        config.scale_factor = Double(NSScreen.main?.backingScaleFactor ?? 2)

        var strings: [UnsafeMutablePointer<CChar>] = []
        func copy(_ value: String) -> UnsafePointer<CChar> {
            let pointer = strdup(value)!
            strings.append(pointer)
            return UnsafePointer(pointer)
        }
        defer { strings.forEach { free($0) } }
        config.working_directory = directory.map(copy)
        config.command = command.map(copy)
        var variables = environment.map { ghostty_env_var_s(key: copy($0.key), value: copy($0.value)) }
        variables.withUnsafeMutableBufferPointer {
            config.env_vars = $0.baseAddress
            config.env_var_count = $0.count
            surface = ghostty_surface_new(app, &config)
        }
        // O Ghostty troca o conteúdo na main thread, então o ajuste sai no mesmo quadro.
        frames = layer?.observe(\.contents) { [weak self] _, _ in MainActor.assumeIsolated { self?.anchor() } }
        registerForDraggedTypes([.fileURL, .string])
        // Com ⌘ pressionado o AppKit não entrega keyUp, e o terminal acharia que a tecla ficou presa.
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyUp) { [weak self] event in
            guard let self, event.modifierFlags.contains(.command), self.window?.firstResponder === self else { return event }
            self.keyUp(with: event)
            return nil
        }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// Encerra o shell e libera a memória. A view não pode ser usada depois.
    public func close() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        frames = nil
        if let surface { ghostty_surface_free(surface) }
        surface = nil
    }

    // MARK: Operações

    /// Processo em primeiro plano no pseudoterminal.
    public var foregroundProcess: pid_t { surface.map { pid_t(truncatingIfNeeded: ghostty_surface_foreground_pid($0)) } ?? 0 }

    public var tty: String? {
        guard let surface else { return nil }
        let name = ghostty_surface_tty_name(surface)
        defer { ghostty_string_free(name) }
        guard let pointer = name.ptr else { return nil }
        return String(decoding: UnsafeRawBufferPointer(start: pointer, count: Int(name.len)), as: UTF8.self)
    }

    @discardableResult
    public func perform(_ action: String) -> Bool {
        guard let surface else { return false }
        return ghostty_surface_binding_action(surface, action, UInt(action.utf8.count))
    }

    /// Escreve bytes no shell como se fossem digitados, sem colagem e sem interpretação.
    public func send(_ text: String) {
        perform("text:" + text.utf8.map { String(format: "\\x%02x", $0) }.joined())
    }

    /// Cola texto. Programas com colagem delimitada recebem tudo de uma vez, sem executar.
    public func paste(_ text: String) {
        guard let surface else { return }
        text.withCString { ghostty_surface_text(surface, $0, UInt(text.utf8.count)) }
    }

    /// Faz o programa se redesenhar por inteiro, com a mesma mudança de tamanho de uma janela real.
    public func requestRedraw() {
        guard let surface else { return }
        let size = convertToBacking(frame.size)
        let cell = ghostty_surface_size(surface).cell_height_px
        ghostty_surface_set_size(surface, UInt32(size.width), UInt32(size.height) - cell)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.syncSize() }
    }

    public func setVisible(_ visible: Bool) {
        if let surface { ghostty_surface_set_occlusion(surface, visible) }
    }

    public func setDark(_ dark: Bool) {
        if let surface { ghostty_surface_set_color_scheme(surface, dark ? GHOSTTY_COLOR_SCHEME_DARK : GHOSTTY_COLOR_SCHEME_LIGHT) }
    }

    /// Texto visível, ou todo o histórico. Lido sob demanda, nunca observado.
    public func text(scrollback: Bool = false) -> String {
        guard let surface else { return "" }
        let tag = scrollback ? GHOSTTY_POINT_SCREEN : GHOSTTY_POINT_VIEWPORT
        let selection = ghostty_selection_s(
            top_left: ghostty_point_s(tag: tag, coord: GHOSTTY_POINT_COORD_TOP_LEFT, x: 0, y: 0),
            bottom_right: ghostty_point_s(tag: tag, coord: GHOSTTY_POINT_COORD_BOTTOM_RIGHT, x: 0, y: 0),
            rectangle: false)
        var text = ghostty_text_s()
        guard ghostty_surface_read_text(surface, selection, &text) else { return "" }
        defer { ghostty_surface_free_text(surface, &text) }
        return String(cString: text.text)
    }

    public var selection: String? {
        guard let surface else { return nil }
        var text = ghostty_text_s()
        guard ghostty_surface_read_selection(surface, &text) else { return nil }
        defer { ghostty_surface_free_text(surface, &text) }
        return String(cString: text.text)
    }

    func completeClipboard(_ text: String, state: UnsafeMutableRawPointer, confirmed: Bool) {
        guard let surface else { return }
        "text/plain".withCString { mime in
            text.withCString { data in
                var content = ghostty_clipboard_content_s(mime: mime, data: data, len: text.utf8.count)
                withUnsafePointer(to: &content) {
                    var complete = ghostty_clipboard_complete_s(contents: $0, contents_len: 1, available: nil, available_len: 0, confirmed: confirmed, remember: false)
                    ghostty_surface_complete_clipboard_request(surface, &complete, state)
                }
            }
        }
    }

    func handle(_ action: ghostty_action_s) -> Bool {
        let value = action.action
        switch action.tag {
        case GHOSTTY_ACTION_SET_TITLE:
            onEvent(.title(String(cString: value.set_title.title)))
        case GHOSTTY_ACTION_PWD:
            onEvent(.directory(String(cString: value.pwd.pwd)))
        case GHOSTTY_ACTION_DESKTOP_NOTIFICATION:
            onEvent(.message(title: String(cString: value.desktop_notification.title), body: String(cString: value.desktop_notification.body)))
        case GHOSTTY_ACTION_COMMAND_FINISHED:
            let finished = value.command_finished
            onEvent(.commandFinished(exitCode: finished.exit_code < 0 ? nil : Int(finished.exit_code), duration: .nanoseconds(Int64(clamping: finished.duration))))
        case GHOSTTY_ACTION_SEARCH_TOTAL:
            onEvent(.searchTotal(value.search_total.total < 0 ? nil : value.search_total.total))
        case GHOSTTY_ACTION_SEARCH_SELECTED:
            onEvent(.searchSelected(value.search_selected.selected < 0 ? nil : value.search_selected.selected))
        case GHOSTTY_ACTION_OPEN_URL:
            let url = value.open_url
            onEvent(.openURL(String(decoding: UnsafeRawBufferPointer(start: url.url, count: Int(url.len)), as: UTF8.self)))
        case GHOSTTY_ACTION_RING_BELL:
            onEvent(.bell)
        case GHOSTTY_ACTION_MOUSE_SHAPE:
            cursor = switch value.mouse_shape {
            case GHOSTTY_MOUSE_SHAPE_POINTER: .pointingHand
            case GHOSTTY_MOUSE_SHAPE_TEXT: .iBeam
            default: .arrow
            }
            window?.invalidateCursorRects(for: self)
        case GHOSTTY_ACTION_MOUSE_VISIBILITY:
            NSCursor.setHiddenUntilMouseMoves(value.mouse_visibility == GHOSTTY_MOUSE_HIDDEN)
        default:
            return false
        }
        return true
    }

    // MARK: Começar de baixo

    /// Desce a view até a última linha com conteúdo encostar na base. As linhas vazias ficam fora da área visível.
    /// Programas de tela cheia ocupam a última linha e não se movem.
    func anchor() {
        guard let surface, let superview, frame.height > 1 else { return }
        let size = ghostty_surface_size(surface)
        let cell = convertFromBacking(NSSize(width: 0, height: CGFloat(size.cell_height_px))).height
        guard size.rows > 1, cell > 0 else { return }
        // Busca binária pela primeira linha a partir da qual tudo é vazio.
        var used = 0, end = Int(size.rows)
        while used < end {
            let middle = (used + end) / 2
            if isBlank(from: middle, columns: Int(size.columns), rows: Int(size.rows)) { end = middle } else { used = middle + 1 }
        }
        if !isAtPrompt {
            var (x, y, width, height) = (0.0, 0.0, 0.0, 0.0)
            ghostty_surface_ime_point(surface, &x, &y, &width, &height)
            used = max(used, Int((y / cell).rounded(.down)))
        }
        let offset = -CGFloat(max(Int(size.rows) - used, 0)) * cell
        if abs(frame.origin.y - superview.bounds.minY - offset) > 0.5 { setFrameOrigin(NSPoint(x: 0, y: offset)) }
    }

    private func isBlank(from row: Int, columns: Int, rows: Int) -> Bool {
        guard let surface else { return true }
        func point(_ x: Int, _ y: Int) -> ghostty_point_s { .init(tag: GHOSTTY_POINT_VIEWPORT, coord: GHOSTTY_POINT_COORD_EXACT, x: UInt32(x), y: UInt32(y)) }
        var text = ghostty_text_s()
        guard ghostty_surface_read_text(surface, .init(top_left: point(0, row), bottom_right: point(columns - 1, rows - 1), rectangle: false), &text) else { return true }
        defer { ghostty_surface_free_text(surface, &text) }
        return UnsafeRawBufferPointer(start: text.text, count: Int(text.text_len)).allSatisfy { $0 <= 0x20 }
    }

    // MARK: Tamanho e foco

    public override var acceptsFirstResponder: Bool { true }

    public override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        syncSize()
    }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        viewDidChangeBackingProperties()
    }

    public override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        guard let window, let surface else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.contentsScale = window.backingScaleFactor
        CATransaction.commit()
        ghostty_surface_set_content_scale(surface, window.backingScaleFactor, window.backingScaleFactor)
        if let id = window.screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32 {
            ghostty_surface_set_display_id(surface, id)
        }
        syncSize()
    }

    private func syncSize() {
        guard let surface, window != nil, frame.width > 1, frame.height > 1 else { return }
        let size = convertToBacking(frame.size)
        ghostty_surface_set_size(surface, UInt32(size.width), UInt32(size.height))
    }

    public override func becomeFirstResponder() -> Bool {
        if let surface { ghostty_surface_set_focus(surface, true) }
        onEvent(.focused)
        return true
    }

    public override func resignFirstResponder() -> Bool {
        // Voltam para a frente da fila de uma vez. Uma a uma, sairiam em ordem inversa.
        for event in redirected.reversed() { NSApp.postEvent(event, atStart: true) }
        redirected = []
        if let surface { ghostty_surface_set_focus(surface, false) }
        return true
    }

    // MARK: Mouse

    public override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .mouseMoved, .inVisibleRect, .activeAlways], owner: self))
        super.updateTrackingAreas()
    }

    public override func resetCursorRects() { addCursorRect(bounds, cursor: cursor) }

    private func button(_ event: NSEvent, _ state: ghostty_input_mouse_state_e, _ button: ghostty_input_mouse_button_e) {
        guard let surface else { return }
        _ = ghostty_surface_mouse_button(surface, state, button, event.modifierFlags.ghostty)
    }

    private func moved(_ event: NSEvent) {
        guard let surface else { return }
        let point = convert(event.locationInWindow, from: nil)
        ghostty_surface_mouse_pos(surface, point.x, bounds.height - point.y, event.modifierFlags.ghostty)
    }

    public override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        moved(event)
        button(event, GHOSTTY_MOUSE_PRESS, GHOSTTY_MOUSE_LEFT)
    }
    public override func mouseUp(with event: NSEvent) {
        button(event, GHOSTTY_MOUSE_RELEASE, GHOSTTY_MOUSE_LEFT)
        // Com texto selecionado o teclado fica aqui, para o ⌘C copiar.
        if selection == nil { _ = onRedirectInput() }
    }
    public override func rightMouseDown(with event: NSEvent) {
        guard let surface, ghostty_surface_mouse_captured(surface) else { return super.rightMouseDown(with: event) }
        button(event, GHOSTTY_MOUSE_PRESS, GHOSTTY_MOUSE_RIGHT)
    }
    public override func rightMouseUp(with event: NSEvent) {
        guard let surface, ghostty_surface_mouse_captured(surface) else { return super.rightMouseUp(with: event) }
        button(event, GHOSTTY_MOUSE_RELEASE, GHOSTTY_MOUSE_RIGHT)
    }
    public override func otherMouseDown(with event: NSEvent) { button(event, GHOSTTY_MOUSE_PRESS, GHOSTTY_MOUSE_MIDDLE) }
    public override func otherMouseUp(with event: NSEvent) { button(event, GHOSTTY_MOUSE_RELEASE, GHOSTTY_MOUSE_MIDDLE) }
    public override func mouseMoved(with event: NSEvent) { moved(event) }
    public override func mouseEntered(with event: NSEvent) { moved(event) }
    public override func mouseDragged(with event: NSEvent) { moved(event) }
    public override func rightMouseDragged(with event: NSEvent) { moved(event) }
    public override func otherMouseDragged(with event: NSEvent) { moved(event) }
    public override func mouseExited(with event: NSEvent) {
        guard let surface, NSEvent.pressedMouseButtons == 0 else { return }
        ghostty_surface_mouse_pos(surface, -1, -1, event.modifierFlags.ghostty)
    }

    public override func scrollWheel(with event: NSEvent) {
        guard let surface else { return }
        let precise = event.hasPreciseScrollingDeltas
        let momentum: ghostty_input_mouse_momentum_e = switch event.momentumPhase {
        case .began: GHOSTTY_MOUSE_MOMENTUM_BEGAN
        case .stationary: GHOSTTY_MOUSE_MOMENTUM_STATIONARY
        case .changed: GHOSTTY_MOUSE_MOMENTUM_CHANGED
        case .ended: GHOSTTY_MOUSE_MOMENTUM_ENDED
        case .cancelled: GHOSTTY_MOUSE_MOMENTUM_CANCELLED
        case .mayBegin: GHOSTTY_MOUSE_MOMENTUM_MAY_BEGIN
        default: GHOSTTY_MOUSE_MOMENTUM_NONE
        }
        let factor = precise ? 2.0 : 1.0
        ghostty_surface_mouse_scroll(surface, event.scrollingDeltaX * factor, event.scrollingDeltaY * factor, (precise ? 1 : 0) | Int32(momentum.rawValue) << 1)
    }

    // MARK: Menu Editar

    @objc public func copy(_ sender: Any?) { perform("copy_to_clipboard") }
    @objc public func paste(_ sender: Any?) {
        guard onRedirectInput() else { perform("paste_from_clipboard"); return }
        afterFocusMoves { NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: nil) }
    }

    private func afterFocusMoves(_ action: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [weak self] in
            // Se o foco não saiu daqui, repetir o evento giraria para sempre.
            if let self, self.window?.firstResponder !== self { action() }
        }
    }
    public override func selectAll(_ sender: Any?) { perform("select_all") }

    // MARK: Arrastar e soltar

    public override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        onEvent(.dropTarget(true))
        return .copy
    }

    public override func draggingExited(_ sender: (any NSDraggingInfo)?) { onEvent(.dropTarget(false)) }
    public override func draggingEnded(_ sender: any NSDraggingInfo) { onEvent(.dropTarget(false)) }

    public override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        let pasteboard = sender.draggingPasteboard
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty,
           onDrop?(urls) == true { return true }
        guard let text = pasteboard.terminalText else { return false }
        window?.makeFirstResponder(self)
        paste(text)
        return true
    }

    // MARK: Teclado

    public override func keyDown(with event: NSEvent) {
        guard let surface else { return }
        if !event.modifierFlags.contains(.command), onRedirectInput() {
            redirected.append(event)
            return
        }
        if [36, 53, 76].contains(event.keyCode) || event.characters?.first?.isNumber == true { onEvent(.answerKey) }
        let wanted = ghostty_surface_key_translation_mods(surface, event.modifierFlags.ghostty)
        var flags = event.modifierFlags
        for (flag, bit) in [(NSEvent.ModifierFlags.shift, GHOSTTY_MODS_SHIFT), (.control, GHOSTTY_MODS_CTRL), (.option, GHOSTTY_MODS_ALT), (.command, GHOSTTY_MODS_SUPER)] {
            if wanted.rawValue & bit.rawValue != 0 { flags.insert(flag) } else { flags.remove(flag) }
        }
        // Reusar o mesmo evento quando nada mudou: métodos de entrada como o coreano dependem da identidade.
        let translated = flags == event.modifierFlags ? event : NSEvent.keyEvent(
            with: event.type, location: event.locationInWindow, modifierFlags: flags, timestamp: event.timestamp,
            windowNumber: event.windowNumber, context: nil, characters: event.characters(byApplyingModifiers: flags) ?? "",
            charactersIgnoringModifiers: event.charactersIgnoringModifiers ?? "", isARepeat: event.isARepeat, keyCode: event.keyCode) ?? event

        let action = event.isARepeat ? GHOSTTY_ACTION_REPEAT : GHOSTTY_ACTION_PRESS
        keyText = []
        defer { keyText = nil }
        let wasComposing = !markedText.isEmpty
        redispatched = nil
        interpretKeyEvents([translated])
        syncPreedit(clear: wasComposing)

        let composing = !markedText.isEmpty || wasComposing
        let committed = (keyText ?? []).filter { !(composing && $0.isControl) }
        if !committed.isEmpty {
            for text in committed {
                if wasComposing { sendCommitted(text) } else { key(action, event, translated: translated, text: text) }
            }
        } else if !(composing && (event.characters ?? "").isControl) {
            key(action, event, translated: translated, text: translated.terminalCharacters, composing: composing)
        }
    }

    public override func keyUp(with event: NSEvent) { key(GHOSTTY_ACTION_RELEASE, event) }

    public override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.type == .keyDown, window?.firstResponder === self, let surface else { return false }
        var input = event.ghosttyKey(GHOSTTY_ACTION_PRESS)
        let bound = (event.characters ?? "").withCString { input.text = $0; return ghostty_surface_key_is_binding(surface, input, nil) }
        if bound { keyDown(with: event); return true }
        // ⌃/ viraria um bipe do sistema; terminais tratam como ⌃_.
        if event.charactersIgnoringModifiers == "\r", event.modifierFlags.contains(.control) { keyDown(with: event); return true }
        guard event.timestamp != 0, !event.modifierFlags.isDisjoint(with: [.command, .control]) else { redispatched = nil; return false }
        if redispatched == event.timestamp { redispatched = nil; keyDown(with: event); return true }
        redispatched = event.timestamp
        return false
    }

    public override func flagsChanged(with event: NSEvent) {
        let bit: UInt32
        switch event.keyCode {
        case 0x39: bit = GHOSTTY_MODS_CAPS.rawValue
        case 0x38, 0x3C: bit = GHOSTTY_MODS_SHIFT.rawValue
        case 0x3B, 0x3E: bit = GHOSTTY_MODS_CTRL.rawValue
        case 0x3A, 0x3D: bit = GHOSTTY_MODS_ALT.rawValue
        case 0x37, 0x36: bit = GHOSTTY_MODS_SUPER.rawValue
        default: return
        }
        guard markedText.isEmpty else { return }
        key(event.modifierFlags.ghostty.rawValue & bit != 0 ? GHOSTTY_ACTION_PRESS : GHOSTTY_ACTION_RELEASE, event)
    }

    private func key(_ action: ghostty_input_action_e, _ event: NSEvent, translated: NSEvent? = nil, text: String? = nil, composing: Bool = false) {
        guard let surface else { return }
        var input = event.ghosttyKey(action, translated: translated?.modifierFlags)
        input.composing = composing
        if let text, !text.isEmpty, !text.isControl {
            text.withCString { input.text = $0; _ = ghostty_surface_key(surface, input) }
        } else {
            _ = ghostty_surface_key(surface, input)
        }
    }

    private func sendCommitted(_ text: String) {
        guard let surface else { return }
        var input = ghostty_input_key_s()
        input.action = GHOSTTY_ACTION_PRESS
        text.withCString { input.text = $0; _ = ghostty_surface_key(surface, input) }
    }

    private func syncPreedit(clear: Bool = true) {
        guard let surface else { return }
        if !markedText.isEmpty {
            markedText.withCString { ghostty_surface_preedit(surface, $0, UInt(markedText.utf8.count)) }
        } else if clear {
            ghostty_surface_preedit(surface, nil, 0)
        }
    }

    // MARK: Acessibilidade

    public override func isAccessibilityElement() -> Bool { true }
    public override func accessibilityRole() -> NSAccessibility.Role? { .textArea }
    public override func accessibilityLabel() -> String? { "Terminal" }
    public override func accessibilityValue() -> Any? { text() }
    public override func accessibilitySelectedText() -> String? { selection }
}

// MARK: - Métodos de entrada

extension TerminalView: @preconcurrency NSTextInputClient {
    public func hasMarkedText() -> Bool { !markedText.isEmpty }
    public func markedRange() -> NSRange { markedText.isEmpty ? NSRange(location: NSNotFound, length: 0) : NSRange(location: 0, length: markedText.utf16.count) }
    public func selectedRange() -> NSRange { NSRange(location: 0, length: 0) }
    public func validAttributesForMarkedText() -> [NSAttributedString.Key] { [] }
    public func attributedSubstring(forProposedRange range: NSRange, actualRange: NSRangePointer?) -> NSAttributedString? { nil }
    public func characterIndex(for point: NSPoint) -> Int { 0 }

    public func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        markedText = (string as? NSAttributedString)?.string ?? string as? String ?? ""
        if keyText == nil { syncPreedit() }
    }

    public func unmarkText() {
        guard !markedText.isEmpty else { return }
        markedText = ""
        syncPreedit()
    }

    public func insertText(_ string: Any, replacementRange: NSRange) {
        let text = (string as? NSAttributedString)?.string ?? string as? String ?? ""
        unmarkText()
        if keyText != nil { keyText?.append(text) } else if !text.isEmpty { sendCommitted(text) }
    }

    public func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer?) -> NSRect {
        guard let surface, let window else { return .zero }
        var (x, y, width, height) = (0.0, 0.0, 0.0, 0.0)
        ghostty_surface_ime_point(surface, &x, &y, &width, &height)
        return window.convertToScreen(convert(NSRect(x: x, y: bounds.height - y, width: width, height: height), to: nil))
    }

    public override func doCommand(by selector: Selector) {
        // Atalho com ⌘ ou ⌃ que ninguém tratou: volta pela fila para ser codificado no keyDown.
        if let redispatched, let event = NSApp.currentEvent, event.timestamp == redispatched { NSApp.sendEvent(event) }
    }
}

private extension String {
    /// Inclui o Delete (0x7F): enviado como texto, o libghostty descartaria o ⌥ de ⌥⌫.
    var isControl: Bool { unicodeScalars.count == 1 && (unicodeScalars.first!.value < 0x20 || self == "\u{7F}") }
}

private extension NSEvent.ModifierFlags {
    var ghostty: ghostty_input_mods_e {
        var bits: UInt32 = 0
        for (flag, bit) in [(Self.shift, GHOSTTY_MODS_SHIFT), (.control, GHOSTTY_MODS_CTRL), (.option, GHOSTTY_MODS_ALT), (.command, GHOSTTY_MODS_SUPER), (.capsLock, GHOSTTY_MODS_CAPS)] where contains(flag) {
            bits |= bit.rawValue
        }
        for (mask, bit) in [(NX_DEVICERSHIFTKEYMASK, GHOSTTY_MODS_SHIFT_RIGHT), (NX_DEVICERCTLKEYMASK, GHOSTTY_MODS_CTRL_RIGHT), (NX_DEVICERALTKEYMASK, GHOSTTY_MODS_ALT_RIGHT), (NX_DEVICERCMDKEYMASK, GHOSTTY_MODS_SUPER_RIGHT)] where rawValue & UInt(mask) != 0 {
            bits |= bit.rawValue
        }
        return ghostty_input_mods_e(bits)
    }
}

private extension NSEvent {
    func ghosttyKey(_ action: ghostty_input_action_e, translated: ModifierFlags? = nil) -> ghostty_input_key_s {
        var input = ghostty_input_key_s()
        input.action = action
        input.keycode = UInt32(keyCode)
        input.mods = modifierFlags.ghostty
        input.consumed_mods = (translated ?? modifierFlags).subtracting([.control, .command]).ghostty
        if type == .keyDown || type == .keyUp, let scalar = characters(byApplyingModifiers: [])?.unicodeScalars.first {
            input.unshifted_codepoint = scalar.value
        }
        return input
    }

    /// Texto da tecla, sem caracteres de controle nem a área privada usada pelas teclas de função.
    var terminalCharacters: String? {
        guard let characters else { return nil }
        if characters.unicodeScalars.count == 1, let scalar = characters.unicodeScalars.first {
            if scalar.value < 0x20 { return self.characters(byApplyingModifiers: modifierFlags.subtracting(.control)) }
            if (0xF700...0xF8FF).contains(scalar.value) { return nil }
        }
        return characters
    }
}

/// Área visível do terminal. A view dele pode estar mais abaixo, então cliques e arquivos no espaço vazio também são dele.
public final class TerminalContainer: NSView {
    private weak var terminal: TerminalView?

    public override init(frame: NSRect) {
        super.init(frame: frame)
        clipsToBounds = true
        registerForDraggedTypes([.fileURL, .string])
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    public func host(_ view: TerminalView) {
        terminal = view
        guard view.superview !== self else { return }
        view.frame = bounds
        view.autoresizingMask = [.width, .height]
        addSubview(view)
        view.setVisible(true)
        view.anchor()
    }

    public override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : terminal }
    public override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { terminal?.draggingEntered(sender) ?? [] }
    public override func draggingExited(_ sender: (any NSDraggingInfo)?) { terminal?.draggingExited(sender) }
    public override func draggingEnded(_ sender: any NSDraggingInfo) { terminal?.draggingEnded(sender) }
    public override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool { terminal?.performDragOperation(sender) ?? false }
}
