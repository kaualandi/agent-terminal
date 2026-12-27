import Core
import SwiftUI

struct IslandView: View {
    @Bindable var island: Island
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let content = island.content, hasNotch = island.notch != nil
        VStack(spacing: 0) {
            if let notch = island.notch, content == .installed { Color.clear.frame(height: notch.height) }
            else if let notch = island.notch, content != .resting { bar(content).frame(height: notch.height) }
            else if content == .working || content == .list { bar(content).frame(height: 32) }
            expanded(content).padding(.top, hasNotch || content == .working || content == .list ? 0 : 12)
        }
        .frame(width: width(content))
        .fixedSize(horizontal: true, vertical: true)
        .background(.black, in: IslandShape(isAttached: hasNotch, radius: content == .working ? 12 : 24))
        .contentShape(.rect)
        .onHover { if island.pinned == nil { island.isExpanded = $0 && (content == .working || content == .list) } }
        // Pedido respondido: não há mais o que manter aberto.
        .onChange(of: content) { if content == .resting || content == .working { island.collapse() } }
        .opacity(content == .resting ? 0 : 1)
        .animation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.15), value: content)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        // O painel nunca fica ativo, e sem isto a ação principal perderia a cor.
        .environment(\.controlActiveState, .key)
    }

    private func width(_ content: Island.Content) -> CGFloat {
        let notch = island.notch?.width ?? 60
        return switch content {
        case .resting: notch
        case .working: notch + 2 * 48
        case .list: max(420, notch + 2 * 48)
        case .waiting, .finished: max(480, notch + 2 * 48)
        case .installed: max(512, notch + 2 * 48)
        }
    }

    /// Faixa ao lado da câmera. O centro fica vazio.
    private func bar(_ content: Island.Content) -> some View {
        HStack {
            Button { if content == .list { island.collapse() } else { island.isExpanded = true } } label: {
                Image((model.waiting.first ?? model.working.first ?? island.agents.first)?.symbol ?? "face").frame(width: 34, height: 28)
            }
            .accessibilityLabel(content == .list ? "Recolher ilha" : "Ver agentes")
            Spacer()
            if !model.waiting.isEmpty {
                Label("\(model.waiting.count)", image: "front_hand").foregroundStyle(.orange).accessibilityLabel("\(model.waiting.count) aguardando")
            } else if !model.working.isEmpty {
                Text("\(model.working.count)").foregroundStyle(.blue).accessibilityLabel("\(model.working.count) trabalhando")
            }
        }
        .labelIconToTitleSpacing(3)
        .fontWeight(.semibold)
        .monospacedDigit()
        .buttonStyle(.plain)
        .padding(.horizontal, 14)
    }

    @ViewBuilder private func expanded(_ content: Island.Content) -> some View {
        switch content {
        case .resting, .working: EmptyView()
        case .list: list
        case .waiting:
            let items = island.items, index = min(island.position, items.count - 1)
            if items.indices.contains(index) { WaitingView(island: island, item: items[index], index: index, count: items.count).id(items[index].id) }
        case .finished(let id): if let pane = island.pane(id) { FinishedView(island: island, pane: pane).id(id) }
        case .installed: installed
        }
    }

    private var installed: some View {
        HStack(alignment: .top, spacing: 20) {
            Image("face").resizable().frame(width: 84, height: 84).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Instalado").font(.system(size: 15, weight: .semibold))
                    Text(island.installerError ?? "Nada depende de você agora.").foregroundStyle(.secondary)
                }
                .padding(.top, 4)
                HStack(spacing: 8) {
                    Button("Ejetar instalador", action: island.ejectInstaller).buttonStyle(.borderedProminent)
                    Button("Agora não", action: island.dismissInstaller)
                }
                .controlSize(.large)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 36)
        .padding(.top, 8)
        .padding(.bottom, 22)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(island.agents) { pane in
                Button { island.open(pane) } label: {
                    HStack(spacing: 10) {
                        Image(pane.symbol).frame(width: 18).foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(pane.title).fontWeight(.semibold)
                            Text(pane.project).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        StatusLabel(status: pane.status).font(.subheadline).frame(maxWidth: 170, alignment: .trailing)
                    }
                    .lineLimit(1)
                    .padding(.vertical, 5)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            if island.agents.isEmpty { Text("Nenhum agente aberto").foregroundStyle(.secondary) }
            Divider().padding(.vertical, 6)
            CaffeineButton().buttonStyle(.plain)
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 16)
    }
}

private struct WaitingView: View {
    let island: Island
    let item: Island.Item
    let index: Int, count: Int
    /// A ilha abre sozinha, então um clique que já estava a caminho não pode aprovar nada.
    @State private var isArmed = false

    var body: some View {
        let request = item.connection?.request
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                Image(item.pane.symbol).foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 1) {
                    Text(headline(request)).fontWeight(.semibold)
                    Text(item.pane.project).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                if count > 1 {
                    Button("Anterior", image: .chevronLeft) { island.position = (index + count - 1) % count }
                    Text("\(index + 1) de \(count)").font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                    Button("Próximo", image: .chevronRight) { island.position = (index + 1) % count }
                }
                Button("Recolher", image: .keyboardArrowUp, action: island.dismiss)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            detail(request?.detail ?? item.pane.status.text)
            HStack {
                if request != nil {
                    Button("Permitir") { island.decide(.allow, item) }.buttonStyle(.borderedProminent).disabled(!isArmed)
                    Button("Negar") { island.decide(.deny, item) }.disabled(!isArmed)
                }
                Spacer()
                Button("Abrir sessão") { island.open(item.pane) }
            }
            .controlSize(.large)
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 18)
        .task { try? await Task.sleep(for: .milliseconds(700)); isArmed = true }
    }

    private func headline(_ request: PermissionRequest?) -> String {
        guard let request else { return "\(item.pane.speaker) precisa de você" }
        return request.isCommand ? "\(item.pane.kind) quer rodar um comando" : "\(item.pane.kind) quer usar \(request.tool)"
    }

    /// Inteiro, sem reticências. O que não cabe na altura rola.
    private func detail(_ text: String) -> some View {
        ViewThatFits(in: .vertical) {
            line(text)
            ScrollView { line(text) }.scrollIndicators(.visible)
        }
        .frame(maxHeight: 300)
        .background(.white.opacity(0.1), in: .rect(cornerRadius: 12))
    }

    private func line(_ text: String) -> some View {
        Text(text).font(.code(14)).lineSpacing(3).textSelection(.disabled)
            .fixedSize(horizontal: false, vertical: true).padding(12).frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct FinishedView: View {
    let island: Island
    let pane: Pane
    @State private var text = ""
    @State private var dictation: Dictation?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                Image("check_circle").foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 1) {
                    Text(pane.title).fontWeight(.semibold)
                    Text(pane.lastResponse.isEmpty ? pane.project : pane.lastResponse).font(.subheadline).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                Spacer()
                Button("Abrir sessão") { island.open(pane) }
                Button("Recolher", image: .keyboardArrowUp, action: island.dismiss).labelStyle(.iconOnly).buttonStyle(.plain)
            }
            HStack {
                TextField("Responder ao \(pane.kind)", text: $text).textFieldStyle(.plain).onSubmit(send)
                Button("Ditar", image: dictation == nil ? .mic : .micFill, action: dictate).foregroundStyle(dictation == nil ? .white : .red)
                Button("Enviar", image: .arrowUpward, action: send).disabled(text.isEmpty)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(.white.opacity(0.12), in: .capsule)
            if let error = dictation?.error { Text(error).font(.subheadline).foregroundStyle(.secondary) }
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 18)
        .onChange(of: dictation?.text) { if let spoken = dictation?.text, !spoken.isEmpty { text = spoken } }
        .onDisappear { dictation?.stop() }
    }

    private func dictate() {
        if let dictation { dictation.stop(); self.dictation = nil; return }
        let new = Dictation()
        dictation = new
        Task { await new.start() }
    }

    private func send() {
        guard !text.allSatisfy(\.isWhitespace) else { return }
        island.reply(text, to: pane)
    }
}

/// Presa ao topo, continua a curva do notch para a borda da tela. Solta, é uma cápsula.
private struct IslandShape: Shape {
    let isAttached: Bool
    var radius: CGFloat
    var animatableData: CGFloat { get { radius } set { radius = newValue } }

    func path(in rect: CGRect) -> Path {
        guard isAttached else { return Path(roundedRect: rect, cornerRadius: min(radius, rect.height / 2), style: .continuous) }
        let ear: CGFloat = 8
        var path = Path()
        path.move(to: CGPoint(x: rect.minX - ear, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY + ear), control: CGPoint(x: rect.minX, y: rect.minY))
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.maxX, y: rect.maxY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.maxX, y: rect.minY), radius: radius)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + ear))
        path.addQuadCurve(to: CGPoint(x: rect.maxX + ear, y: rect.minY), control: CGPoint(x: rect.maxX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}
