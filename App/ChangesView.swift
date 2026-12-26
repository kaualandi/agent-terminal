import Core
import SwiftUI

struct ChangesView: View {
    @Environment(AppModel.self) private var model
    let files: Files
    @State private var selected: String?
    @State private var isWriting = false
    @State private var message = ""
    @State private var error: String?
    @FocusState private var messageFocused: Bool

    var body: some View {
        let changes = files.changes ?? []
        let current = changes.first { $0.path == selected } ?? changes.first
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(changes.isEmpty ? "Alterações" : changes.count == 1 ? "1 arquivo alterado" : "\(changes.count) arquivos alterados").fontWeight(.semibold)
                if !changes.isEmpty { Counts(added: changes.reduce(0) { $0 + $1.added }, removed: changes.reduce(0) { $0 + $1.removed }) }
                Spacer()
                Button("Fechar alterações", image: .close) { files.panel = files.documents.last.map { .document($0.url) } }.labelStyle(.iconOnly).buttonStyle(.borderless)
            }
            .padding(14)
            Divider()
            if let current {
                ScrollView {
                    VStack(spacing: 2) { ForEach(changes) { row($0, isSelected: $0.path == current.path) } }.padding(8)
                }
                .frame(maxHeight: min(CGFloat(changes.count) * 32 + 16, 180))
                Divider()
                if current.isBinary { ContentUnavailableView("Arquivo sem prévia de texto", image: "draft") } else { DiffView(lines: current.lines).id(current.path) }
                Divider()
                actions(changes)
            } else if files.changes != nil {
                ContentUnavailableView(files.isRepository ? "Nenhuma alteração" : "Esta pasta não é um repositório git", image: files.isRepository ? "check_circle" : "folder_off")
            } else { ProgressView().frame(maxHeight: .infinity) }
        }
    }

    private func row(_ file: FileDiff, isSelected: Bool) -> some View {
        Button { selected = file.path } label: {
            HStack {
                Image(FileIcon.symbol(URL(filePath: file.path))).foregroundStyle(.muted)
                Text(file.path).lineLimit(1).truncationMode(.head)
                Spacer()
                Counts(added: file.added, removed: file.removed)
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(isSelected ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 8))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func actions(_ changes: [FileDiff]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if isWriting {
                TextField("Mensagem do commit", text: $message, axis: .vertical).lineLimit(2...6).focused($messageFocused).onAppear { DispatchQueue.main.async { messageFocused = true } }
            }
            if let error { Text(error).font(.subheadline).foregroundStyle(Color.removed).lineLimit(6).textSelection(.enabled) }
            HStack {
                Button(isWriting ? "Confirmar commit" : "Criar commit") { isWriting ? commit(changes.map(\.path)) : (isWriting = true) }
                    .buttonStyle(.borderedProminent)
                    .disabled(isWriting && message.allSatisfy(\.isWhitespace))
                if isWriting { Button("Cancelar") { isWriting = false; error = nil } }
                else { Button("Pedir ajuste") { model.focusTerminal() } }
                Spacer()
            }
        }
        .padding(14)
    }

    private func commit(_ paths: [String]) {
        Task {
            error = await files.commit(paths, message: message)
            if error == nil { (isWriting, message) = (false, "") }
        }
    }
}

private struct Counts: View {
    let added: Int, removed: Int
    var body: some View {
        HStack(spacing: 6) { Text("+\(added)").foregroundStyle(Color.added); Text("−\(removed)").foregroundStyle(Color.removed) }
            .font(.subheadline).monospacedDigit().fixedSize()
            .accessibilityElement().accessibilityLabel("\(added) linhas adicionadas, \(removed) removidas")
    }
}

struct DiffView: View {
    let lines: [FileDiff.Line]
    var scrolls = true

    var body: some View {
        Group { if scrolls { ScrollView { rows } } else { rows } }.font(.code(12))
    }

    private var rows: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { row($1) }
        }
        .padding(.vertical, 6)
    }

    private func row(_ line: FileDiff.Line) -> some View {
        let (sign, color): (String, Color) = switch line.kind {
        case .added: ("+", .added)
        case .removed: ("−", .removed)
        case .context: (" ", .clear)
        case .header: ("", .secondary)
        }
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            if line.kind != .header {
                Text(line.old.map(String.init) ?? "").frame(width: 34, alignment: .trailing).foregroundStyle(Color.faint)
                Text(line.new.map(String.init) ?? "").frame(width: 34, alignment: .trailing).foregroundStyle(Color.faint)
                Text(sign).foregroundStyle(color)
            }
            Text(line.text.isEmpty ? " " : line.text).foregroundStyle(line.kind == .header ? AnyShapeStyle(.muted) : AnyShapeStyle(.primary)).textSelection(.enabled)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 1.5)
        .background(color.opacity(line.kind == .header ? 0.08 : 0.16))
    }
}
