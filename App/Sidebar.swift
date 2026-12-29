import SwiftUI

struct Sidebar: View {
    @Environment(AppModel.self) private var model
    @State private var collapsed: Set<String> = []
    @FocusState private var listFocused: Bool

    var body: some View {
        let files = model.files
        VStack(spacing: 8) {
            // O seletor segmentado do sistema não mostra ícone e texto juntos.
            HStack(spacing: 0) {
                segment("Sessões", image: .viewList, isOn: !files.showsTree) { files.showsTree = false }
                segment("Arquivos", image: .folder, isOn: files.showsTree) { files.showsTree = true }
            }
            .padding(2)
            .background(.quinary, in: .capsule)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Mostrar")
            .padding(.horizontal, 10)
            if files.showsTree { FileTree(files: files) } else { sessions }
            footer
        }
    }

    private func segment(_ title: String, image: ImageResource, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) { Image(image).resizable().frame(width: 16, height: 16).accessibilityHidden(true); Text(title).fontWeight(.medium) }
                .frame(maxWidth: .infinity, minHeight: 28)
                .background(isOn ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var sessions: some View {
        // O clique deixaria o teclado na lista. Quem anda por ela com as setas continua nela.
        let chosen = Binding { model.focusedPane } set: {
            model.focusedPane = $0
            leaveList()
        }
        return List(selection: chosen) {
            if model.panes.isEmpty { Text("Suas sessões aparecem aqui.").foregroundStyle(.muted) }
            ForEach(model.projects) { project in
                Section(isExpanded: expanded(project.id)) {
                    ForEach(project.panes) { pane in
                        let beside = model.focusedPane != pane.id && model.selected?.panes[pane.id] != nil
                        PaneRow(pane: pane)
                            .listRowBackground(beside ? RoundedRectangle(cornerRadius: 10).fill(.quaternary.opacity(0.5)).padding(.horizontal, 10) : nil)
                    }
                } header: {
                    HStack(spacing: 5) {
                        if project.isServer { Image("dns").resizable().frame(width: 14, height: 14).accessibilityLabel("Servidor") }
                        Text(project.name).lineLimit(1)
                    }
                }
            }
        }
        .focused($listFocused)
        // Clicar na aba que já está selecionada não muda a seleção, só dá o teclado à lista.
        .onChange(of: listFocused) { if listFocused { leaveList() } }
    }

    private func leaveList() {
        if NSApp.currentEvent?.type != .keyDown { DispatchQueue.main.async { model.focusTerminal() } }
    }

    private func expanded(_ project: String) -> Binding<Bool> {
        Binding { !collapsed.contains(project) } set: { if $0 { collapsed.remove(project) } else { collapsed.insert(project) } }
    }

    private var footer: some View {
        HStack {
            Button("Nova aba", image: .add) { model.newTab() }
                .buttonStyle(.borderless)
                .help("Nova aba (⌘T)")
            Spacer()
            let frozen = model.panes.count(where: { $0.frozen != nil })
            Text("\(model.panes.count) \(model.panes.count == 1 ? "sessão" : "sessões"), \(model.panes.reduce(0) { $0 + $1.memory }.megabytes)\(frozen == 0 ? "" : ", \(frozen) \(frozen == 1 ? "congelada" : "congeladas")")")
                .monospacedDigit()
                .foregroundStyle(.muted)
        }
        .font(.subheadline)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

private struct PaneRow: View {
    let pane: Pane

    var body: some View {
        HStack(spacing: 8) {
            Image(pane.symbol).frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(pane.title).fontWeight(.semibold).lineLimit(1)
                    Spacer(minLength: 0)
                    if pane.status.isUrgent {
                        Image("front_hand").resizable().frame(width: 14, height: 14).foregroundStyle(.white).padding(2).background(pane.status.color, in: .circle)
                    }
                }
                HStack(spacing: 4) {
                    Text(pane.status.text).lineLimit(1).fontWeight(pane.status.isUrgent ? .semibold : nil).foregroundStyle(pane.status.isUrgent ? AnyShapeStyle(.primary) : AnyShapeStyle(.muted))
                    Spacer(minLength: 4)
                    Text(pane.memory.megabytes).monospacedDigit().foregroundStyle(.muted)
                }
                .font(.subheadline)
            }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(pane.kind), \(pane.title)\(pane.remote.map { ", servidor \($0.host)" } ?? "")")
        .accessibilityValue("\(pane.status.text), \(pane.memory.megabytes)")
    }
}

struct StatusLabel: View {
    let status: Status

    var body: some View {
        HStack(spacing: 4) {
            StatusIcon(status: status)
            Text(status.text).lineLimit(1).foregroundStyle(status.isUrgent ? AnyShapeStyle(.primary) : AnyShapeStyle(.muted))
        }
    }
}

extension Status {
    var isUrgent: Bool { if case .needsYou = self { true } else { false } }
}
