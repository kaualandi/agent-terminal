import Core
import SwiftUI

/// Histórico ou sugestões, logo acima da barra.
struct EntrySuggestions: View {
    @Bindable var entry: Entry

    var body: some View {
        if let found = entry.found { HistoryList(found: found, selection: $entry.selection, choose: entry.submit) }
        else if !entry.completions.isEmpty { CompletionList(completions: entry.completions, selection: $entry.selection, choose: entry.acceptCompletion) }
    }
}

struct EntryBar: View {
    let entry: Entry
    /// Largura de destino, para o conteúdo não oscilar enquanto a barra estica.
    let width: CGFloat
    let glass: Namespace.ID
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // O selo nunca some: sem largura para ele ao lado, sobe para a linha de cima.
        let remote = entry.pane?.remote, stacked = width < 560
        return VStack(alignment: .leading, spacing: 6) {
            if let remote, stacked { ServerSeal(remote: remote) }
            line(seal: stacked ? nil : remote)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .animation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.2), value: entry.destination)
    }

    private func line(seal: Remote?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            if let seal { ServerSeal(remote: seal) }
            indicator
            EntryField(entry: entry, width: width).id(ObjectIdentifier(entry)).transition(.blurReplace)
            if let hint, width > 640 { Text(hint).font(.subheadline).foregroundStyle(.muted).fixedSize() }
            Button("Enviar", image: .arrowUpward, action: entry.submit)
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .foregroundStyle(entry.text.isEmpty ? AnyShapeStyle(.muted) : AnyShapeStyle(.white))
                .frame(width: 28, height: 28)
                .background(entry.text.isEmpty ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.tint), in: .circle)
                .contentShape(.circle)
                // Centro do botão na altura do texto, sem aumentar a barra.
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
                .disabled(entry.text.isEmpty)
                .matchedGeometryEffect(id: "action", in: glass, properties: .position)
        }
    }

    private var indicator: some View {
        let agent = entry.destination == .agent
        return Button(action: entry.toggleDestination) {
            Label(entry.isSearching ? "Histórico" : agent ? "Claude" : "Comando", image: entry.isSearching ? "history" : agent ? "claude" : "terminal")
                .id(agent)
                .transition(.blurReplace)
                .fixedSize()
                .fontWeight(.semibold)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(agent ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary), in: .capsule)
                .foregroundStyle(agent ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        }
        .buttonStyle(.plain)
        .matchedGeometryEffect(id: "kind", in: glass, properties: .position, anchor: .leading)
        .help("Trocar o destino (⌘I)")
        .accessibilityLabel("Destino: \(agent ? "Claude" : "Comando")")
    }

    private var hint: String? {
        if entry.isSearching { return "Return usa · Esc fecha" }
        if entry.text.isEmpty { return nil }
        if entry.destination == .agent, let pane = entry.pane, let remote = pane.remote {
            return pane.rescue?.isRunning == true ? "O Claude ainda está trabalhando" : "Return · o Claude roda neste Mac e age em \(remote.host)"
        }
        if entry.destination == .agent { return "Return abre o Claude · ⌘I troca para Comando" }
        return [entry.completions.isEmpty ? nil : "Tab escolhe", entry.suggestion.isEmpty ? nil : "→ aceita o texto cinza"].compactMap(\.self).joined(separator: " · ")
    }
}

/// Um campo por painel: texto, desfazer e composição de um nunca chegam ao outro.
private struct EntryField: View {
    @Environment(AppModel.self) private var model
    @Bindable var entry: Entry
    let width: CGFloat
    @FocusState private var focused: Bool
    /// O foco foi pedido e o cursor ainda não foi para o fim.
    @State private var isSettling = true

    var body: some View {
        TextField(entry.isSearching ? "Buscar no histórico" : width < 260 ? "" : width < 520 ? "Digite aqui" : "Digite um comando ou peça algo ao Claude", text: $entry.text, axis: .vertical)
            .textFieldStyle(.plain)
            .font(.code(13))
            .lineLimit(1...8)
            .autocorrectionDisabled()
            .focused($focused)
            .background(alignment: .topLeading) {
                if !entry.suggestion.isEmpty, !entry.text.contains("\n") {
                    Text("\(Text(entry.text).foregroundStyle(.clear))\(Text(entry.suggestion).foregroundStyle(Color.faint))")
                        .font(.code(13))
                        .lineLimit(1)
                        .accessibilityHidden(true)
                }
            }
            .onKeyPress(phases: [.down, .repeat], action: handle)
            .onAppear { focused = model.palette == nil }
            .onChange(of: entry.focusRequest) {
                if !focused { isSettling = true }
                focused = true
            }
            .onChange(of: focused) { if focused { settle() } else { isSettling = true } }
    }

    /// Ganhar foco seleciona tudo, e a próxima tecla apagaria o que já estava escrito.
    private func settle() {
        guard isSettling, let editor else { return }
        isSettling = false
        if editor.selectedRange().length > 0 { editor.setSelectedRange(NSRange(location: editor.string.utf16.count, length: 0)) }
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        // A tecla pode chegar antes do aviso de foco.
        settle()
        if press.modifiers.contains(.control) {
            switch press.key {
            case "c": entry.clear()
            case "d" where entry.text.isEmpty: entry.pane?.terminal.send("\u{4}")
            default: return .ignored
            }
            return .handled
        }
        switch press.key {
        case .return where !press.modifiers.isDisjoint(with: [.shift, .option]): editor?.insertNewlineIgnoringFieldEditor(nil)
        case .return: entry.submit()
        case .tab: entry.acceptCompletion()
        case .escape: entry.cancel()
        case .upArrow: return entry.move(-1) ? .handled : .ignored
        case .downArrow: return entry.move(1) ? .handled : .ignored
        case .rightArrow where isCaretAtEnd: return entry.acceptSuggestion() ? .handled : .ignored
        default: return .ignored
        }
        return .handled
    }

    private var editor: NSTextView? { entry.pane?.terminal.window?.firstResponder as? NSTextView }
    private var isCaretAtEnd: Bool { editor?.selectedRange() == NSRange(location: entry.text.utf16.count, length: 0) }
}

private struct CompletionList: View {
    let completions: [Completion]
    @Binding var selection: Int
    let choose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(completions.enumerated()), id: \.offset) { index, item in
                SuggestionRow(isSelected: index == selection) { selection = index; choose() } content: {
                    Image(item.kind.symbol).frame(width: 18)
                    Text(item.name).font(.code(13)).lineLimit(1).layoutPriority(1)
                    Spacer(minLength: 12)
                    Text(item.detail).font(.subheadline).opacity(0.7).lineLimit(1)
                }
            }
        }
        .padding(6)
        .frame(maxWidth: 440)
        .glassEffect(in: .rect(cornerRadius: 16))
    }
}

private struct HistoryList: View {
    let found: [HistoryEntry]
    @Binding var selection: Int
    let choose: () -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(found.enumerated()), id: \.offset) { index, item in
                        SuggestionRow(isSelected: index == selection) { selection = index; choose() } content: {
                            Image(failed(item) ? "error" : "history").frame(width: 18)
                            Text(item.command.replacing("\n", with: " ↩ ")).font(.code(13)).lineLimit(1)
                            Spacer(minLength: 12)
                            Text(details(item)).font(.subheadline).opacity(0.7).lineLimit(1).fixedSize()
                        }
                        .id(index)
                    }
                }
            }
            .onChange(of: selection) { proxy.scrollTo(selection) }
        }
        .overlay { if found.isEmpty { Text("Nada no histórico").foregroundStyle(.muted) } }
        .frame(height: min(max(CGFloat(found.count) * 30, 60), 240))
        .padding(6)
        .frame(maxWidth: 760)
        .glassEffect(in: .rect(cornerRadius: 16))
    }

    private func failed(_ item: HistoryEntry) -> Bool { item.exitCode.map { $0 != 0 } ?? false }

    private func details(_ item: HistoryEntry) -> String {
        let time = item.date == .distantPast ? nil : item.date.formatted(.relative(presentation: .named).locale(Locale(identifier: "pt_BR")))
        return [failed(item) ? "erro \(item.exitCode!)" : nil, item.project, time].compactMap(\.self).joined(separator: " · ")
    }
}

struct SuggestionRow<Content: View>: View {
    let isSelected: Bool
    let action: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) { content }
                .padding(.horizontal, 10)
                .frame(height: 30)
                .contentShape(.rect)
                .background(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 10))
                .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private extension Completion.Kind {
    var symbol: String {
        switch self {
        case .command: "terminal"
        case .subcommand: "chevron_right"
        case .option: "remove"
        case .file: "draft"
        case .folder: "folder"
        case .branch: "fork_right"
        }
    }
}
