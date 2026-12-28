import SwiftUI

/// Faixa reservada sob cada terminal, onde a barra pousa quando o painel ganha foco.
struct FooterSlots: PreferenceKey {
    static let defaultValue: [UUID: Anchor<CGRect>] = [:]
    static func reduce(value: inout [UUID: Anchor<CGRect>], nextValue: () -> [UUID: Anchor<CGRect>]) { value.merge(nextValue()) { $1 } }
}

/// Uma barra só para todos os painéis. Viaja até o que está em foco e se transforma no que ele precisa.
struct FooterLayer: View {
    let pane: Pane
    let slots: [UUID: Anchor<CGRect>]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landed: Landing?

    private struct Landing: Equatable { let pane: UUID, slot: CGRect }

    var body: some View {
        GeometryReader { geometry in
            // Ao trocar de aba a faixa nova leva um instante para existir. Até lá a barra fica onde estava.
            if let landing = slots[pane.id].map({ Landing(pane: pane.id, slot: geometry[$0]) }) ?? landed {
                let slot = landing.slot
                // Só a troca de painel anima. Redimensionar a janela ou a divisão acompanha na hora.
                let travels = !reduceMotion && landed != nil && landed?.pane != landing.pane
                let goesRight = slot.minX > landed?.slot.minX ?? 0
                let front = travels ? Animation.spring(duration: 0.32, bounce: 0.12) : nil
                let back = travels ? Animation.spring(duration: 0.5, bounce: 0.18) : nil
                PaneFooter(pane: pane, width: slot.width - 24)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                    // A borda da frente chega antes da de trás: o vidro estica e se recolhe.
                    .animation(goesRight ? back : front) { $0.modifier(Inset(edge: .leading, length: slot.minX)) }
                    .animation(goesRight ? front : back) { $0.modifier(Inset(edge: .trailing, length: geometry.size.width - slot.maxX)) }
                    .animation(travels ? .spring(duration: 0.42, bounce: 0.15) : nil) { $0.modifier(Inset(edge: .bottom, length: geometry.size.height - slot.maxY)) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .onChange(of: landing, initial: true) { landed = landing }
            }
        }
    }
}

/// Recuo com animação própria. Com `padding`, o SwiftUI moveria todas as bordas na mesma curva.
private nonisolated struct Inset: ViewModifier, Animatable {
    let edge: Edge.Set
    var length: CGFloat
    var animatableData: CGFloat { get { length } set { length = newValue } }

    @MainActor func body(content: Content) -> some View { content.padding(edge, length) }
}

/// A entrada quando o shell está livre, o estado do programa quando não está.
private struct PaneFooter: View {
    enum Kind { case entry, agent, remote, running }

    let pane: Pane
    let width: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var glass

    private var kind: Kind? {
        if pane.showsEntry { return .entry }
        if pane.agent != nil || pane.frozen != nil { return .agent }
        if let remote = pane.remote, remote.stage != .active, remote.stage != .declined { return .remote }
        return pane.isRunning ? .running : nil
    }

    var body: some View {
        let kind = kind
        VStack(alignment: .leading, spacing: 8) {
            if kind == .entry { EntrySuggestions(entry: pane.entry) }
            if let kind {
                ZStack {
                    switch kind {
                    case .entry: EntryBar(entry: pane.entry, width: width, glass: glass).transition(.blurReplace)
                    case .agent: AgentBar(pane: pane, glass: glass).transition(.blurReplace)
                    case .remote: if let remote = pane.remote { RemoteBar(remote: remote).transition(.blurReplace) }
                    case .running: running.transition(.blurReplace)
                    }
                }
                .glassEffect(in: .rect(cornerRadius: kind == .entry ? 22 : 18))
                .transition(.blurReplace)
            }
        }
        // Cresce para cima, sobre o terminal, em vez de caber na faixa.
        .fixedSize(horizontal: false, vertical: true)
        .animation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.2), value: kind)
    }

    private var running: some View {
        HStack(spacing: 8) {
            if let remote = pane.remote { ServerSeal(remote: remote) }
            Label(pane.kind, image: pane.symbol).foregroundStyle(.muted)
                .matchedGeometryEffect(id: "kind", in: glass, properties: .position, anchor: .leading)
            Spacer()
            StatusLabel(status: pane.status)
        }
        .padding(.horizontal, 16)
        .frame(height: 36)
    }
}
