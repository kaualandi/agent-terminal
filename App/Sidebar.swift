import SwiftUI

struct Sidebar: View {
    @Environment(AppModel.self) private var model
    @State private var collapsed: Set<String> = []

    var body: some View {
        @Bindable var model = model
        List(selection: $model.focusedPane) {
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
        .safeAreaInset(edge: .bottom) { footer }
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
                .foregroundStyle(.secondary)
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
            Image(systemName: pane.symbol).frame(width: 18).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(pane.title).fontWeight(.semibold).lineLimit(1)
                HStack(spacing: 4) {
                    StatusLabel(status: pane.status)
                    Spacer(minLength: 4)
                    Text(pane.memory.megabytes).monospacedDigit().foregroundStyle(.secondary)
                }
                .font(.subheadline)
            }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(pane.kind), \(pane.title)")
        .accessibilityValue("\(pane.status.text), \(pane.memory.megabytes)")
    }
}

struct StatusLabel: View {
    let status: Status

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: status.symbol).foregroundStyle(status.color).imageScale(.small)
            Text(status.text).lineLimit(1).foregroundStyle(status.isUrgent ? .primary : .secondary)
        }
    }
}

extension Status {
    var isUrgent: Bool { if case .needsYou = self { true } else { false } }
}
