import Core
import SwiftUI

/// Fica entre o terminal e a barra: o Claude congelado, a oferta depois de um erro, ou o Claude que está resolvendo.
struct RescueArea: View {
    let pane: Pane

    var body: some View {
        if let frozen = pane.frozen { card(.secondary, image: "ac_unit", dashed: true) { FrozenView(pane: pane, frozen: frozen) } }
        else if let failure = pane.failure { card(.secondary, dashed: true) { OfferView(pane: pane, failure: failure) } }
        else if let rescue = pane.rescue { card(color(rescue)) { RescueCard(pane: pane, rescue: rescue) } }
    }

    private func color(_ rescue: RescueSession) -> Color {
        switch rescue.outcome {
        case nil: rescue.asks.isEmpty ? .blue : .orange
        case .resolved: .green
        case .answered, .stopped, .undone: .secondary
        case .failed: .red
        }
    }

    private func card(_ color: Color, image: String = "claude", dashed: Bool = false, @ViewBuilder content: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(image).frame(width: 28, height: 28).overlay { Circle().stroke(color, style: StrokeStyle(lineWidth: 1.5, dash: dashed ? [3, 3] : [])) }.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8, content: content).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .overlay(alignment: .top) { Divider() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(pane.frozen == nil ? "Claude em segundo plano" : "Claude congelado")
    }
}

private struct FrozenView: View {
    let pane: Pane
    let frozen: Pane.Frozen
    @Environment(AppModel.self) private var model

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { text.fixedSize(); Spacer(minLength: 0); button }
            VStack(alignment: .leading, spacing: 8) { text; button }
        }
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Congelado às \(frozen.date.formatted(date: .omitted, time: .shortened)) para liberar memória").fontWeight(.semibold)
            Text("A conversa volta inteira. Servidores MCP e tarefas em segundo plano começam de novo.").font(.subheadline).foregroundStyle(.muted)
        }
    }

    /// Return só retoma o painel em foco, nunca um vizinho da divisão.
    private var button: some View {
        Button { pane.resume() } label: { Text("Retomar  ↩") }
            .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).fixedSize()
            .keyboardShortcut(model.focusedPane == pane.id ? .defaultAction : nil)
            .accessibilityLabel("Retomar o Claude")
    }
}

private struct OfferView: View {
    let pane: Pane
    let failure: Rescue.Failure

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { text.fixedSize(); Spacer(minLength: 0); buttons }
            VStack(alignment: .leading, spacing: 8) { text; HStack { buttons } }
        }
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("O Claude pode resolver isto").fontWeight(.semibold)
            Text(scope).font(.subheadline).foregroundStyle(.muted).help(scope)
        }
    }

    private var scope: String {
        if let remote = pane.remote { return "Roda neste Mac, age por SSH em \(remote.host) e pergunta antes de mudar algo." }
        return "Roda em segundo plano, só lê e propõe a correção. Nada muda até você executar."
    }

    @ViewBuilder private var buttons: some View {
        Button("Agora não") { pane.dismissFailure() }.buttonStyle(.plain).padding(.horizontal, 8).fixedSize()
        Button { pane.resolve() } label: { Text("Resolver  ⌘J") }
            .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).fixedSize()
            .help("Envia ao Claude o comando, o código de saída e o fim da saída")
            .accessibilityLabel("Resolver com o Claude")
    }
}

private struct RescueCard: View {
    @Environment(AppModel.self) private var model
    let pane: Pane
    let rescue: RescueSession

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { title.fixedSize(); Spacer(minLength: 0); buttons }
            VStack(alignment: .leading, spacing: 8) { title; HStack { buttons } }
        }
        .frame(minHeight: 28)
        if !rescue.text.isEmpty, !isFailed, rescue.outcome != .undone { message(rescue.text) }
        if !rescue.changes.isEmpty { diff }
        if let error = rescue.undoError { Text(error).font(.subheadline).foregroundStyle(Color.removed) }
        if !shown.isEmpty { steps }
        if let ask = rescue.asks.first { AskView(pane: pane, rescue: rescue, ask: ask).id(ask.id) }
    }

    private var isFailed: Bool { if case .failed = rescue.outcome { true } else { false } }

    private var title: some View {
        HStack(spacing: 8) {
            Text(headline).fontWeight(.semibold)
            TimelineView(.periodic(from: rescue.started, by: rescue.isRunning ? 1 : 3600)) { context in
                Text(detail(at: rescue.ended ?? context.date)).foregroundStyle(.muted).monospacedDigit()
            }
        }
        .lineLimit(1)
    }

    private var headline: String {
        switch rescue.outcome {
        case nil: rescue.asks.isEmpty ? "Claude resolvendo" : rescue.host == nil ? "Claude propõe uma mudança" : "Claude parou para perguntar"
        case .resolved: "Claude resolveu"
        case .answered: "Claude terminou"
        case .stopped: "Claude interrompido"
        case .undone: "Edição desfeita"
        case .failed(let message): message.isEmpty ? "O Claude não conseguiu continuar" : message
        }
    }

    private func detail(at date: Date) -> String {
        let time = Self.duration(date.timeIntervalSince(rescue.started))
        if rescue.host == nil, !rescue.asks.isEmpty, !rescue.hasApproved { return "nada mudou ainda" }
        guard let host = rescue.host else { return rescue.isRunning ? "em segundo plano, \(time)" : "em \(time)" }
        return rescue.isRunning ? "por SSH em \(host), \(time)" : "em \(time), por SSH em \(host)"
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let seconds = max(seconds, 0.1)
        return seconds < 10 ? seconds.formatted(.number.precision(.fractionLength(seconds < 1 ? 1 : 0)).locale(Locale(identifier: "pt_BR"))) + " s"
            : seconds < 60 ? "\(Int(seconds)) s" : "\(Int(seconds) / 60) min \(Int(seconds) % 60) s"
    }

    @ViewBuilder private var buttons: some View {
        Button("Abrir sessão") { model.open(rescue) }.buttonStyle(.plain).padding(.horizontal, 8).fixedSize()
            .help(rescue.isRunning ? "Para o segundo plano e continua a conversa em uma nova aba" : "Continua a conversa em uma nova aba")
        if rescue.isRunning {
            Button("Parar", image: .stopCircle, action: rescue.stop).labelStyle(.iconOnly).buttonStyle(.plain).help("Parar o Claude")
        } else {
            if !rescue.changes.isEmpty { Button("Desfazer edição", action: rescue.undo).buttonBorderShape(.capsule).fixedSize() }
            Button("Fechar", image: .close) { pane.closeRescue() }.labelStyle(.iconOnly).buttonStyle(.plain)
        }
    }

    private func message(_ text: String) -> some View {
        Fitted(maxHeight: 140) { Text(text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
    }

    private var diff: some View { ChangedLines(files: rescue.changes) }

    /// Só os últimos, para o cartão não tomar o terminal. Com a edição à vista, basta a prova de que funcionou.
    private var shown: [RescueSession.Step] {
        if rescue.outcome == .undone { return [] }
        if !rescue.changes.isEmpty, let last = rescue.steps.last(where: \.isRepeat) { return [last] }
        // O que espera resposta já aparece por inteiro no pedido.
        return rescue.asks.isEmpty ? rescue.steps.suffix(4) : rescue.steps.filter { $0.ended != nil }.suffix(3)
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(shown) { step in
                HStack(spacing: 8) {
                    StatusIcon(status: step.ended == nil ? (rescue.asks.isEmpty ? .working : .needsYou("")) : step.failed ? .failed("") : .finished)
                        .accessibilityLabel(step.ended == nil ? "Em andamento" : step.failed ? "Com erro" : "Pronto")
                    Text(step.verb).fixedSize()
                    Text(step.detail.replacing("\n", with: " ↩ ")).font(.code(12)).foregroundStyle(.muted).lineLimit(1).truncationMode(.middle).help(step.detail)
                    Spacer(minLength: 8)
                    Text(step.ended.map { Self.duration($0.timeIntervalSince(step.started)) } ?? "agora").font(.code(11)).foregroundStyle(.muted).fixedSize()
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct ChangedLines: View {
    let files: [FileDiff]

    var body: some View {
        let lines = files.flatMap { file in (files.count > 1 ? [FileDiff.Line(header: file.path)] : []) + file.lines.filter { [.added, .removed].contains($0.kind) } }
        Fitted(maxHeight: 150) { DiffView(lines: lines, scrolls: false) }.clipShape(.rect(cornerRadius: 8))
    }
}

/// No servidor, permite ou nega. Neste Mac, é uma proposta: executa, ajusta antes ou descarta.
private struct AskView: View {
    let pane: Pane
    let rescue: RescueSession
    let ask: RescueSession.Ask
    /// O pedido surge sozinho, então um clique que já estava a caminho não pode aprovar nada.
    @State private var isArmed = false
    @State private var draft: String?
    @FocusState private var isEditing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(ask.title, image: "front_hand").fontWeight(.semibold).foregroundStyle(Color.changed)
            // Inteiro, sem reticências. O que não cabe na altura rola.
            if let draft {
                TextEditor(text: Binding { self.draft ?? "" } set: { self.draft = $0 }).font(.code(13)).scrollContentBackground(.hidden).padding(6)
                    .frame(height: min(CGFloat(draft.count { $0 == "\n" } + 2) * 18 + 12, 160)).background(.quaternary, in: .rect(cornerRadius: 8))
                    .focused($isEditing).onAppear { isEditing = true }
                    .accessibilityLabel("Texto que será executado")
            } else if ask.changes.isEmpty {
                Fitted(maxHeight: 160) { Text(ask.detail).font(.code(15)).fixedSize(horizontal: false, vertical: true) }
            } else { ChangedLines(files: ask.changes) }
            if let command = ask.repeats {
                HStack(spacing: 6) { Text("Depois repete").foregroundStyle(.muted); Fitted(maxHeight: 60) { Text(command).font(.code(12)).fixedSize(horizontal: false, vertical: true) } }.font(.subheadline)
            }
            if let reason = ask.reason, !reason.isEmpty { Text("O Claude diz: \(reason)").font(.subheadline).foregroundStyle(.muted).lineLimit(3) }
            HStack {
                Button(rescue.host == nil ? "Executar" : "Permitir") { answer(true) }.buttonStyle(.borderedProminent)
                if let text = ask.editable, draft == nil, rescue.host == nil { Button("Editar antes") { draft = text } }
                Button(rescue.host == nil ? "Descartar" : "Negar") { answer(false) }
                if rescue.asks.count > 1 { Text("mais \(rescue.asks.count - 1) na fila").font(.subheadline).foregroundStyle(.muted) }
            }
            .buttonBorderShape(.capsule)
            .disabled(!isArmed)
        }
        .task { try? await Task.sleep(for: .milliseconds(700)); isArmed = true }
    }

    private func answer(_ allowed: Bool) {
        // O campo some com a resposta, e o teclado volta para a barra.
        if draft != nil { pane.entry.focusRequest += 1 }
        rescue.answer(ask, allowed: allowed, edited: allowed && draft != ask.editable ? draft : nil)
    }
}

/// Da altura do conteúdo até o limite. Daí em diante, rola.
private struct Fitted<Content: View>: View {
    let maxHeight: CGFloat
    @ViewBuilder let content: Content
    @State private var height: CGFloat = 0

    var body: some View {
        ScrollView { content.frame(maxWidth: .infinity, alignment: .leading).onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 } }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(height, maxHeight))
    }
}

private extension RescueSession.Step {
    var verb: String {
        let isDone = ended != nil
        if isDenied { return "Não rodou" }
        switch tool {
        case "Read": return isDone ? "Leu" : "Lendo"
        case "Grep", "Glob": return isDone ? "Buscou" : "Buscando"
        case "Edit", "Write": return isDone ? "Editou" : "Editando"
        default: return isRepeat ? (isDone ? "Repetiu" : "Repetindo") : (isDone ? "Rodou" : "Rodando") + (isApproved ? " com sua permissão" : "")
        }
    }
}
