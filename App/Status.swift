import Core
import SwiftUI

/// Estado mostrado para a pessoa. Sempre com ícone e texto, nunca só com cor.
enum Status: Equatable {
    case idle, running, working, resolving, finished, failed(String), needsYou(String)
    /// Memória liberada, zero até a próxima medição.
    case frozen(UInt64)

    /// Encerrar agora perderia trabalho em andamento.
    var isBusy: Bool {
        switch self {
        case .working, .resolving, .needsYou: true
        default: false
        }
    }

    var text: String {
        switch self {
        case .idle: "Ocioso"
        case .running: "Em execução"
        case .working: "Trabalhando"
        case .resolving: "Claude resolvendo"
        case .finished: "Concluído"
        case .failed(let message): message.isEmpty ? "Erro" : "Erro: \(message)"
        case .needsYou(let summary): summary.isEmpty ? "Precisa de você" : summary
        case .frozen(let freed): freed == 0 ? "Congelado" : "Congelado, \(freed.megabytes) liberados"
        }
    }

    var symbol: String {
        switch self {
        case .idle: "bedtime"
        case .running: "play_circle"
        case .working, .resolving: "progress_activity"
        case .finished: "check_circle"
        case .failed: "error"
        case .needsYou: "front_hand"
        case .frozen: "ac_unit"
        }
    }

    var color: Color {
        switch self {
        case .idle, .frozen: .secondary
        case .running, .working, .resolving: .blue
        case .finished: .green
        case .failed: .red
        case .needsYou: .orange
        }
    }
}

/// Gira enquanto o agente trabalha.
struct StatusIcon: View {
    let status: Status
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let icon = Image(status.symbol).foregroundStyle(status.color).imageScale(.small)
        if status.symbol == "progress_activity", !reduceMotion { icon.hidden().overlay { Spinner(symbol: status.symbol, color: NSColor(status.color)) } } else { icon }
    }
}

/// No Core Animation o giro roda fora do app. As animações do SwiftUI gastavam 12% de CPU por agente trabalhando.
private struct Spinner: NSViewRepresentable {
    let symbol: String
    let color: NSColor

    func makeNSView(context: Context) -> SpinnerView { SpinnerView() }
    func updateNSView(_ view: SpinnerView, context: Context) { (view.symbol, view.color, view.needsDisplay) = (symbol, color, true) }
}

private final class SpinnerView: NSView {
    var symbol = "", color = NSColor.labelColor
    private let icon = CALayer()

    override var wantsUpdateLayer: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        wantsLayer = true
        guard window != nil else { return }
        if icon.superlayer == nil { layer?.addSublayer(icon) }
        let turn = CABasicAnimation(keyPath: "transform.rotation.z")
        (turn.fromValue, turn.toValue, turn.duration, turn.repeatCount, turn.isRemovedOnCompletion) = (0, -2 * Double.pi, 1, .infinity, false)
        icon.add(turn, forKey: "turn")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        (icon.bounds.size, icon.position) = (bounds.size, CGPoint(x: bounds.midX, y: bounds.midY))
        CATransaction.commit()
        needsDisplay = true
    }

    /// Chamado também quando a aparência muda, com a cor certa para ela.
    override func updateLayer() {
        guard let image = NSImage(named: symbol), !bounds.isEmpty else { return }
        let scale = window?.backingScaleFactor ?? 2, color = color
        let tinted = NSImage(size: bounds.size, flipped: false) { rect in
            image.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        icon.contentsScale = scale
        icon.contents = tinted.layerContents(forContentsScale: scale)
    }
}

extension Pane {
    var status: Status {
        if let frozen { return .frozen(frozen.memory > memory ? frozen.memory - memory : 0) }
        guard agent != nil || rescue?.isRunning == true else { return remote?.showsEntry == true || command == nil ? .idle : .running }
        return switch activity {
        case .idle: .idle
        case .working: agent == nil ? .resolving : .working
        case .needsYou(let summary): .needsYou(summary)
        case .finished: .finished
        case .failed(let message): .failed(message)
        }
    }

    var symbol: String {
        shownAgent?.symbol ?? "terminal"
    }

    var kind: String { shownAgent?.name ?? "Shell" }

    /// Congelado, o Claude já saiu, mas o painel continua sendo dele.
    private var shownAgent: Agent? { agent ?? (frozen == nil ? nil : .claude) }
}

extension Agent {
    var symbol: String { self == .claude ? "claude" : "codex" }
}

extension UInt64 {
    var megabytes: String { "\(self / 1_048_576) MB" }
}

/// Texto de apoio, no lugar de `.secondary`, que no modo claro tem contraste 3,9:1.
struct Muted: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        environment.backgroundProminence == .increased ? .white.opacity(0.85)
            : environment.colorScheme == .dark ? .white.opacity(0.62) : .black.opacity(0.64)
    }
}

extension ShapeStyle where Self == Muted {
    static var muted: Muted { Muted() }
}

/// Cores de texto com contraste de pelo menos 4,5:1. As do sistema ficam entre 1,9 e 3,9 no modo claro.
extension Color {
    static let faint = dynamic(NSColor(white: 0, alpha: 0.56), NSColor(white: 1, alpha: 0.52))
    static let added = dynamic(NSColor(srgbRed: 0, green: 0.44, blue: 0.12, alpha: 1), .systemGreen)
    static let removed = dynamic(NSColor(srgbRed: 0.76, green: 0, blue: 0.05, alpha: 1), NSColor(srgbRed: 1, green: 0.48, blue: 0.45, alpha: 1))
    static let changed = dynamic(NSColor(srgbRed: 0.6, green: 0.32, blue: 0, alpha: 1), .systemOrange)

    // Mesmas cores dos temas do terminal.
    static let time = dynamic(NSColor(srgbRed: 0x8A / 255, green: 0x5A / 255, blue: 0x2B / 255, alpha: 1), NSColor(srgbRed: 0xD9 / 255, green: 0xB3 / 255, blue: 0x8C / 255, alpha: 1))
    static let machine = dynamic(NSColor(srgbRed: 0x3F / 255, green: 0x7A / 255, blue: 0x3A / 255, alpha: 1), NSColor(srgbRed: 0xA9 / 255, green: 0xCF / 255, blue: 0xA0 / 255, alpha: 1))
    static let day = dynamic(NSColor(srgbRed: 0x2F / 255, green: 0x5F / 255, blue: 0x9E / 255, alpha: 1), NSColor(srgbRed: 0x8F / 255, green: 0xB8 / 255, blue: 0xE8 / 255, alpha: 1))

    private static func dynamic(_ light: NSColor, _ dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light })
    }
}
