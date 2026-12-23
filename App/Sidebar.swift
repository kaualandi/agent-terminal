import SwiftUI

struct Sidebar: View {
    @Environment(AppModel.self) private var model
    @State private var collapsed: Set<String> = []

    var body: some View {
        @Bindable var files = model.files
        VStack(spacing: 8) {
            Picker("Mostrar", selection: $files.showsTree) { Text("Sessões").tag(false); Text("Arquivos").tag(true) }
                .pickerStyle(.segmented).labelsHidden().padding(.horizontal, 12)
            if files.showsTree { FileTree(files: files) } else { sessions }
            footer
        }
    }

    private var sessions: some View {
        @Bindable var model = model
        return List(selection: $model.focusedPane) {
            if model.panes.isEmpty { Text("Suas sessões aparecem aqui.").foregroundStyle(.muted) }
            ForEach(model.projects) { project in
                Section(project.id, isExpanded: expanded(project.id)) {
                    ForEach(project.panes) { pane in
                        let beside = model.focusedPane != pane.id && model.selected?.panes[pane.id] != nil
                        PaneRow(pane: pane)
                            .listRowBackground(beside ? RoundedRectangle(cornerRadius: 10).fill(.quaternary.opacity(0.5)).padding(.horizontal, 10) : nil)
                    }
                }
            }
        }
    }

    private func expanded(_ project: String) -> Binding<Bool> {
        Binding { !collapsed.contains(project) } set: { if $0 { collapsed.remove(project) } else { collapsed.insert(project) } }
    }

    private var footer: some View {
        HStack {
            Button("Nova aba", systemImage: "plus") { model.newTab() }
                .buttonStyle(.borderless)
                .help("Nova aba (⌘T)")
            Spacer()
            Text("\(model.panes.count) \(model.panes.count == 1 ? "sessão" : "sessões"), \(model.panes.reduce(0) { $0 + $1.memory }.megabytes)")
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
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: pane.symbol).frame(width: 18).foregroundStyle(.muted)
            VStack(alignment: .leading, spacing: 2) {
                Text(pane.title).fontWeight(.semibold).lineLimit(1)
                if let remote = pane.remote { ServerSeal(remote: remote, isMenu: false).font(.subheadline) }
                HStack(spacing: 4) {
                    StatusLabel(status: pane.status)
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
            Image(systemName: status.symbol).foregroundStyle(status.color).imageScale(.small)
            Text(status.text).lineLimit(1).foregroundStyle(status.isUrgent ? AnyShapeStyle(.primary) : AnyShapeStyle(.muted))
        }
    }
}

extension Status {
    var isUrgent: Bool { if case .needsYou = self { true } else { false } }
}
