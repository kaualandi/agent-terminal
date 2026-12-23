import SwiftUI
import Terminal

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(model.tabs, selection: $model.selection) { Text($0.title).lineLimit(1) }
        } detail: {
            if let tab = model.current {
                VStack(spacing: 0) {
                    TerminalHost(terminal: tab.terminal).id(tab.id)
                    List(Array(tab.log.enumerated().reversed()), id: \.offset) { Text($0.element).font(.caption.monospaced()).lineLimit(2) }
                        .frame(height: 140)
                }
            }
        }
        .frame(minWidth: 700, minHeight: 500)
        .onChange(of: scheme, initial: true) { TerminalRuntime.shared.setDark(scheme == .dark); model.tabs.forEach { $0.terminal.setDark(scheme == .dark) } }
    }
}

/// Hospeda a superfície sem recriá-la: a view do terminal pertence à sessão, não à interface.
struct TerminalHost: NSViewRepresentable {
    let terminal: TerminalView

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ container: NSView, context: Context) {
        guard terminal.superview !== container else { return }
        container.subviews.forEach { $0.removeFromSuperview() }
        terminal.frame = container.bounds
        terminal.autoresizingMask = [.width, .height]
        container.addSubview(terminal)
        terminal.setVisible(true)
        DispatchQueue.main.async { terminal.window?.makeFirstResponder(terminal) }
    }

    static func dismantleNSView(_ container: NSView, coordinator: ()) {
        for case let terminal as TerminalView in container.subviews { terminal.setVisible(false); terminal.removeFromSuperview() }
    }
}
