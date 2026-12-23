import Foundation

/// Divisão dos painéis de uma sessão: uma árvore binária em que cada folha é um painel.
public indirect enum PaneLayout: Codable, Equatable, Sendable {
    public enum Axis: String, Codable, Sendable { case horizontal, vertical }

    case pane(UUID)
    case split(id: UUID, axis: Axis, ratio: Double, first: PaneLayout, second: PaneLayout)

    public var panes: [UUID] {
        switch self {
        case .pane(let id): [id]
        case .split(_, _, _, let first, let second): first.panes + second.panes
        }
    }

    public func splitting(_ target: UUID, axis: Axis, adding new: UUID) -> PaneLayout {
        switch self {
        case .pane(target): .split(id: UUID(), axis: axis, ratio: 0.5, first: self, second: .pane(new))
        case .pane: self
        case .split(let id, let current, let ratio, let first, let second):
            .split(id: id, axis: current, ratio: ratio, first: first.splitting(target, axis: axis, adding: new), second: second.splitting(target, axis: axis, adding: new))
        }
    }

    /// Remove um painel e entrega o espaço ao vizinho. `nil` quando era o último.
    public func removing(_ target: UUID) -> PaneLayout? {
        switch self {
        case .pane(target): return nil
        case .pane: return self
        case .split(let id, let axis, let ratio, let first, let second):
            guard let first = first.removing(target) else { return second }
            guard let second = second.removing(target) else { return first }
            return .split(id: id, axis: axis, ratio: ratio, first: first, second: second)
        }
    }

    public func resizing(_ target: UUID, to ratio: Double) -> PaneLayout {
        guard case .split(let id, let axis, let current, let first, let second) = self else { return self }
        return .split(id: id, axis: axis, ratio: id == target ? min(max(ratio, 0.1), 0.9) : current,
                      first: first.resizing(target, to: ratio), second: second.resizing(target, to: ratio))
    }
}
