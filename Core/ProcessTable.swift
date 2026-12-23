import Darwin
import Foundation

/// Fotografia dos processos do sistema, para somar a memória de cada sessão e achar agentes.
public struct ProcessTable: Sendable {
    public struct Entry: Sendable {
        public let pid, parent: pid_t
        public let terminal: dev_t
        public init(pid: pid_t, parent: pid_t, terminal: dev_t) { (self.pid, self.parent, self.terminal) = (pid, parent, terminal) }
    }

    let entries: [Entry]
    public init(entries: [Entry]) { self.entries = entries }

    public static func current() -> ProcessTable {
        var name = [CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0]
        var size = 0
        guard sysctl(&name, 4, nil, &size, nil, 0) == 0 else { return ProcessTable(entries: []) }
        let stride = MemoryLayout<kinfo_proc>.stride
        // Folga para processos criados entre as duas chamadas.
        size += 64 * stride
        var list = [kinfo_proc](repeating: kinfo_proc(), count: size / stride)
        guard sysctl(&name, 4, &list, &size, nil, 0) == 0 else { return ProcessTable(entries: []) }
        return ProcessTable(entries: list.prefix(size / stride).map {
            Entry(pid: $0.kp_proc.p_pid, parent: $0.kp_eproc.e_ppid, terminal: $0.kp_eproc.e_tdev)
        })
    }

    /// Processos do terminal e todos os descendentes, inclusive os que se soltaram dele.
    public func processes(on terminal: dev_t) -> [pid_t] {
        var found = Set(entries.filter { $0.terminal == terminal }.map(\.pid))
        let children = Dictionary(grouping: entries, by: \.parent)
        var queue = Array(found)
        while let pid = queue.popLast() {
            for child in children[pid] ?? [] where found.insert(child.pid).inserted { queue.append(child.pid) }
        }
        return found.sorted()
    }

    /// Terminal do processo ou do ancestral mais próximo que tenha um.
    public func terminal(of pid: pid_t) -> dev_t? {
        let byID = Dictionary(entries.map { ($0.pid, $0) }) { first, _ in first }
        var current = byID[pid]
        // O limite evita girar para sempre se a tabela vier inconsistente.
        for _ in 0..<64 {
            guard let entry = current, entry.pid > 1 else { return nil }
            if entry.terminal != -1 { return entry.terminal }
            current = byID[entry.parent]
        }
        return nil
    }

    /// Mesma medida da coluna "Memória" do Monitor de Atividade. Zero para processos de outro usuário.
    public static func memory(of pid: pid_t) -> UInt64 {
        var usage = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &usage) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        return result == 0 ? usage.ri_phys_footprint : 0
    }

    public static func path(of pid: pid_t) -> String {
        var buffer = [UInt8](repeating: 0, count: 4096)
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        return String(decoding: buffer.prefix(Int(max(length, 0))), as: UTF8.self)
    }
}
