import Core
import IOKit.pwr_mgt
import SwiftUI

/// Segura ou libera o bloqueio de hibernação do macOS. Se o app cair, o sistema libera sozinho.
@MainActor @Observable
final class CaffeineControl {
    var mode = Caffeine.Mode(rawValue: UserDefaults.standard.string(forKey: "caffeine") ?? "") ?? .smart {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: "caffeine"); refresh() }
    }
    private(set) var isAwake = false
    @ObservationIgnored private var agents: [Caffeine.Agent] = []
    @ObservationIgnored private var assertion = IOPMAssertionID(0)

    func update(_ agents: [Caffeine.Agent]) {
        self.agents = agents
        refresh()
    }

    private func refresh() {
        let wanted = Caffeine.isAwake(mode, agents: agents, now: .now)
        guard wanted != isAwake else { return }
        if wanted {
            let result = IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleSystemSleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                     "Agent Terminal: modo cafeína" as CFString, &assertion)
            isAwake = result == kIOReturnSuccess
        } else {
            IOPMAssertionRelease(assertion)
            isAwake = false
        }
    }
}

struct CaffeineButton: View {
    @Environment(AppModel.self) private var model
    @State private var isOpen = false

    var body: some View {
        let caffeine = model.caffeine
        Button { isOpen.toggle() } label: {
            HStack(spacing: 3) {
                Image(systemName: caffeine.isAwake ? "cup.and.saucer.fill" : "cup.and.saucer")
                if caffeine.mode == .smart {
                    Text("A").font(.system(size: 9, weight: .bold)).padding(.horizontal, 3).overlay { Capsule().stroke(lineWidth: 1) }
                    if !model.working.isEmpty { Text("\(model.working.count)").monospacedDigit() }
                }
            }
            .foregroundStyle(caffeine.mode == .off ? .secondary : .primary)
        }
        .help("Modo cafeína")
        .accessibilityLabel("Modo cafeína: \(caffeine.mode.title)")
        .popover(isPresented: $isOpen, arrowEdge: .bottom) { CaffeineMenu(caffeine: caffeine, working: model.working) }
    }
}

private struct CaffeineMenu: View {
    @Bindable var caffeine: CaffeineControl
    let working: [Pane]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Modo cafeína", selection: $caffeine.mode) {
                ForEach(Caffeine.Mode.allCases, id: \.self) { mode in
                    VStack(alignment: .leading) {
                        Text(mode.title)
                        Text(mode.explanation).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 3)
                    .tag(mode)
                }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            Divider()
            Text(reason).fontWeight(.medium)
            if caffeine.mode == .smart { ForEach(working) { Label($0.title, systemImage: $0.symbol).lineLimit(1) } }
            Text("A tela ainda pode apagar. Fechar a tampa faz o Mac dormir.").font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(width: 300, alignment: .leading)
    }

    private var reason: String {
        switch caffeine.mode {
        case .off: "O Mac pode dormir."
        case .on: "Acordado até você desligar."
        case .smart where !working.isEmpty && caffeine.isAwake: "Acordado por \(working.count) \(working.count == 1 ? "agente" : "agentes")"
        case .smart where caffeine.isAwake: "Nenhum agente trabalhando. O Mac pode dormir em até 5 minutos."
        case .smart: "Nenhum agente trabalhando. O Mac pode dormir."
        }
    }
}

private extension Caffeine.Mode {
    var title: String {
        switch self {
        case .off: "Desligado"
        case .smart: "Inteligente"
        case .on: "Ligado"
        }
    }

    var explanation: String {
        switch self {
        case .off: "O Mac dorme normalmente."
        case .smart: "Acordado enquanto um agente trabalha."
        case .on: "Acordado até você desligar."
        }
    }
}
