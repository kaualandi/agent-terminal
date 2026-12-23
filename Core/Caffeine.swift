import Foundation

/// Regras do modo cafeína, sem relógio nem energia, para serem testadas.
public enum Caffeine {
    public enum Mode: String, CaseIterable, Sendable { case off, smart, on }

    public struct Agent: Sendable {
        public var isWorking: Bool
        public var lastOutput: Date
        public var stoppedAt: Date?
        public init(isWorking: Bool, lastOutput: Date, stoppedAt: Date?) {
            (self.isWorking, self.lastOutput, self.stoppedAt) = (isWorking, lastOutput, stoppedAt)
        }
    }

    /// Tempo para a pessoa responder depois que o agente para.
    public static let grace: TimeInterval = 5 * 60
    /// Sem nenhuma saída por este tempo, o evento de fim deve ter se perdido.
    public static let silence: TimeInterval = 10 * 60

    public static func isAwake(_ mode: Mode, agents: [Agent], now: Date) -> Bool {
        switch mode {
        case .off: false
        case .on: true
        case .smart: agents.contains { agent in
            agent.isWorking ? now.timeIntervalSince(agent.lastOutput) < silence : agent.stoppedAt.map { now.timeIntervalSince($0) < grace } ?? false
        }
        }
    }
}
