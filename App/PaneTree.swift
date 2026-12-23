import Core
import SwiftUI
import Terminal

/// Desenha a árvore de divisões de uma sessão.
struct PaneTree: View {
    let session: Session
    let layout: PaneLayout

    var body: some View {
        switch layout {
        case .pane(let id):
            if let pane = session.panes[id] { PaneView(session: session, pane: pane).id(id) }
        case .split(let id, let axis, let ratio, let first, let second):
            GeometryReader { geometry in
                let horizontal = axis == .horizontal
                let length = horizontal ? geometry.size.width : geometry.size.height
                let stack = horizontal ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
                stack {
                    PaneTree(session: session, layout: first)
                        .frame(width: horizontal ? length * ratio : nil, height: horizontal ? nil : length * ratio)
                    SplitDivider(axis: axis) { position in
                        session.layout = session.layout.resizing(id, to: position / length)
                    }
                    PaneTree(session: session, layout: second)
                }
                .coordinateSpace(.named(id))
                .environment(\.splitSpace, id)
            }
        }
    }
}

private extension EnvironmentValues {
    @Entry var splitSpace = UUID()
}

private struct SplitDivider: View {
    let axis: PaneLayout.Axis
    let onDrag: (CGFloat) -> Void
    @Environment(\.splitSpace) private var space

    var body: some View {
        let horizontal = axis == .horizontal
        Rectangle().fill(.separator)
            .frame(width: horizontal ? 1 : nil, height: horizontal ? nil : 1)
            .overlay {
                Color.clear
                    .frame(width: horizontal ? 9 : nil, height: horizontal ? nil : 9)
                    .contentShape(.rect)
                    .pointerStyle(horizontal ? .columnResize : .rowResize)
                    .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .named(space)).onChanged {
                        onDrag(horizontal ? $0.location.x : $0.location.y)
                    })
            }
            .zIndex(1)
    }
}

private struct PaneView: View {
    let session: Session
    let pane: Pane

    var body: some View {
        let focused = session.focusedID == pane.id
        let divided = session.panes.count > 1
        VStack(spacing: 0) {
            if divided { header }
            TerminalHost(terminal: pane.terminal, focused: focused && pane.search == nil && !pane.showsEntry)
                .overlay {
                    if pane.isDropTarget {
                        RoundedRectangle(cornerRadius: 12).fill(.tint.opacity(0.12)).stroke(.tint, lineWidth: 2).padding(8)
                            .overlay { Label("Soltar para inserir o caminho", systemImage: "arrow.down.doc").padding(12).glassEffect() }
                            .allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .topTrailing) { if pane.search != nil { SearchBar(pane: pane) } }
            // Altura fixa: trocar a entrada pelo estado do programa não redimensiona o terminal.
            if Pane.hasIntegration {
                Color.clear.frame(height: 64).overlay(alignment: .bottom) { if focused { PaneFooter(pane: pane) } }.zIndex(1)
            }
        }
        .opacity(focused || !divided ? 1 : 0.6)
        .background(Color.terminal)
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: pane.symbol).foregroundStyle(.muted)
            Text(pane.title).fontWeight(.semibold).lineLimit(1)
            Spacer(minLength: 0)
            ViewThatFits(in: .horizontal) {
                StatusLabel(status: pane.status).fixedSize()
                Image(systemName: pane.status.symbol).foregroundStyle(pane.status.color).imageScale(.small).accessibilityLabel(pane.status.text)
            }
        }
        .font(.subheadline)
        .padding(.horizontal, 14)
        .frame(height: 28)
        .accessibilityElement(children: .combine)
    }
}

private struct SearchBar: View {
    @Bindable var pane: Pane
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.muted)
            TextField("Buscar", text: query)
                .textFieldStyle(.plain)
                .frame(width: 200)
                .focused($focused)
                .onSubmit { pane.terminal.perform("navigate_search:next") }
                .onKeyPress(.return, phases: .down) {
                    guard $0.modifiers.contains(.shift) else { return .ignored }
                    pane.terminal.perform("navigate_search:previous")
                    return .handled
                }
                .onExitCommand(perform: close)
            Text(count).monospacedDigit().foregroundStyle(.muted)
            Button("Anterior", systemImage: "chevron.up") { pane.terminal.perform("navigate_search:previous") }
            Button("Próximo", systemImage: "chevron.down") { pane.terminal.perform("navigate_search:next") }
            Button("Fechar busca", systemImage: "xmark", action: close)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .padding(.horizontal, 14)
        .frame(height: 36)
        .glassEffect()
        .padding(12)
        .onAppear { focused = true }
    }

    private var query: Binding<String> {
        Binding { pane.search?.query ?? "" } set: {
            guard pane.search != nil, pane.search?.query != $0 else { return }
            pane.search = .init(query: $0)
            pane.terminal.perform("search:\($0)")
        }
    }

    private var count: String {
        guard let search = pane.search, !search.query.isEmpty, let total = search.total else { return "" }
        return total == 0 ? "Nenhum" : "\((search.selected ?? 0) + 1) de \(total)"
    }

    private func close() {
        pane.terminal.perform("end_search")
        pane.search = nil
    }
}

/// Hospeda a superfície sem recriá-la: a view do terminal pertence ao painel, não à interface.
struct TerminalHost: NSViewRepresentable {
    let terminal: TerminalView
    let focused: Bool

    final class Coordinator { var focused = false }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ container: NSView, context: Context) {
        if terminal.superview !== container {
            terminal.frame = container.bounds
            terminal.autoresizingMask = [.width, .height]
            container.addSubview(terminal)
            terminal.setVisible(true)
        }
        if focused, !context.coordinator.focused {
            DispatchQueue.main.async { terminal.window?.makeFirstResponder(terminal) }
        }
        context.coordinator.focused = focused
    }

    static func dismantleNSView(_ container: NSView, coordinator: Coordinator) {
        for case let terminal as TerminalView in container.subviews {
            terminal.setVisible(false)
            terminal.removeFromSuperview()
        }
    }
}
