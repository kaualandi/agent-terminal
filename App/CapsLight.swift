import AppKit
import IOKit.hidsystem

/// O IOKit exporta, mas não declara. O tipo 2 é um cliente passivo: muda propriedades do teclado e não lê teclas.
@_silgen_name("IOHIDEventSystemClientCreateWithType")
private func passiveHIDClient(_ allocator: CFAllocator?, _ type: UInt32, _ attributes: CFDictionary?) -> IOHIDEventSystemClient?

/// A luz do Caps Lock do teclado embutido como aviso dos agentes. Nunca liga o Caps Lock em si.
@MainActor @Observable
final class CapsLight {
    enum Signal { case off, working, waiting }

    var isEnabled = UserDefaults.standard.bool(forKey: "capsLight") {
        didSet { UserDefaults.standard.set(isEnabled, forKey: "capsLight"); refresh() }
    }
    /// Um Mac sem teclado embutido não mostra a opção.
    var isAvailable: Bool { !keyboards.isEmpty }

    @ObservationIgnored private let client = passiveHIDClient(kCFAllocatorDefault, 2, nil)
    @ObservationIgnored private var wanted = Signal.off
    @ObservationIgnored private var shown = Signal.off
    @ObservationIgnored private var task: Task<Void, Never>?

    init() { restore() }

    /// Segue os agentes. Cada mudança do que `signal` lê chama de novo.
    func follow(_ signal: @escaping @MainActor () -> Signal) {
        wanted = withObservationTracking(signal) { [weak self] in Task { @MainActor in self?.follow(signal) } }
        refresh()
    }

    /// Devolve a luz ao macOS. Também limpa o que um encerramento abrupto deixou acesa.
    func restore() {
        task?.cancel()
        (task, shown) = (nil, .off)
        Self.set("Auto", on: keyboards)
    }

    private func refresh() {
        let signal = isEnabled ? wanted : .off
        guard signal != shown else { return }
        restore()
        shown = signal
        // A luz só acende ou apaga. Devagar é trabalho, duas piscadas rápidas é a vez da pessoa.
        let steps: [(String, Double)] = switch signal {
        case .off: []
        case .working: [("On", 0.8), ("Off", 0.8)]
        case .waiting: [("On", 0.15), ("Off", 0.15), ("On", 0.15), ("Off", 1.2)]
        }
        guard !steps.isEmpty else { return }
        task = Task { [weak self] in
            while let keyboards = self?.keyboards {
                for (state, seconds) in steps {
                    guard !Task.isCancelled else { return }
                    // Com o Caps Lock ligado, a luz volta a mostrá-lo.
                    Self.set(CGEventSource.flagsState(.hidSystemState).contains(.maskAlphaShift) ? "Auto" : state, on: keyboards)
                    try? await Task.sleep(for: .seconds(seconds))
                }
            }
        }
    }

    /// Procurado a cada ciclo: depois de dormir, o Mac pode recriar o teclado.
    private var keyboards: [IOHIDServiceClient] {
        guard let client, let services = IOHIDEventSystemClientCopyServices(client) as? [IOHIDServiceClient] else { return [] }
        return services.filter { IOHIDServiceClientConformsTo($0, 0x01, 0x06) != 0 && IOHIDServiceClientCopyProperty($0, "Built-In" as CFString) as? Bool == true }
    }

    private static func set(_ state: String, on keyboards: [IOHIDServiceClient]) {
        for keyboard in keyboards { IOHIDServiceClientSetProperty(keyboard, "HIDCapsLockLED" as CFString, state as CFString) }
    }
}
