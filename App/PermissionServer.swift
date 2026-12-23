import Core
import Foundation

/// Recebe os pedidos do hook por um socket que só este usuário abre.
/// Roda na thread principal de propósito: se o app travar, o sinal de vida para e o hook devolve o pedido ao terminal.
@MainActor
final class PermissionServer {
    final class Connection: Identifiable {
        let id = UUID()
        fileprivate(set) var request: PermissionRequest?
        /// Terminal do processo que conectou, informado pelo sistema. O programa não tem como fingir outro.
        let terminal: dev_t?
        fileprivate let descriptor: Int32
        fileprivate var received = Data()
        fileprivate var source: DispatchSourceRead?
        fileprivate init(_ descriptor: Int32, terminal: dev_t?) { (self.descriptor, self.terminal) = (descriptor, terminal) }
    }

    static let path = URL.applicationSupportDirectory.appending(path: "Agent Terminal/permission.sock").path
    var onRequest: (Connection) -> Void = { _ in }
    var onClose: (Connection) -> Void = { _ in }
    private var connections: [UUID: Connection] = [:]
    private var listener: DispatchSourceRead?
    private var heartbeat: Timer?

    func start() {
        guard listener == nil else { return }
        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let path = Array(Self.path.utf8)
        // Sem socket, o hook não conecta e o agente pergunta no terminal.
        guard descriptor >= 0, path.count < MemoryLayout.size(ofValue: address.sun_path) else { return }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path) }
        unlink(Self.path)
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard bound == 0, chmod(Self.path, 0o600) == 0, listen(descriptor, 16) == 0 else { Darwin.close(descriptor); return }
        listener = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: .main)
        listener?.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.accept(descriptor) } }
        listener?.setCancelHandler { Darwin.close(descriptor) }
        listener?.resume()
    }

    /// Sem o arquivo do socket, o Codex abre sem o hook e o do Claude sai na hora.
    func stop() {
        unlink(Self.path)
        listener?.cancel()
        listener = nil
        for connection in connections.values { answer(.pass, to: connection) }
    }

    private func accept(_ listener: Int32) {
        let descriptor = Darwin.accept(listener, nil, nil)
        guard descriptor >= 0 else { return }
        var on: Int32 = 1, pid: pid_t = 0, size = socklen_t(MemoryLayout<pid_t>.size)
        setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        _ = fcntl(descriptor, F_SETFL, O_NONBLOCK)
        getsockopt(descriptor, SOL_LOCAL, LOCAL_PEERPID, &pid, &size)
        let connection = Connection(descriptor, terminal: ProcessTable.current().terminal(of: pid))
        connections[connection.id] = connection
        let source = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.read(connection) } }
        source.setCancelHandler { Darwin.close(descriptor) }
        connection.source = source
        source.resume()
        send("ok", to: connection)
        if heartbeat == nil {
            heartbeat = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.beat() } }
        }
    }

    private func beat() {
        for connection in connections.values { send("ok", to: connection) }
        if connections.isEmpty { heartbeat?.invalidate(); heartbeat = nil }
    }

    private func read(_ connection: Connection) {
        var buffer = [UInt8](repeating: 0, count: 65_536)
        let count = Darwin.read(connection.descriptor, &buffer, buffer.count)
        if count < 0, errno == EAGAIN { return }
        guard count > 0, connection.received.count < 8_388_608 else { close(connection); return }
        guard connection.request == nil else { return }
        connection.received += buffer.prefix(count)
        guard let end = connection.received.firstIndex(of: 10) else { return }
        guard let request = PermissionRequest(connection.received[..<end]) else { answer(.pass, to: connection); return }
        connection.request = request
        connection.received = Data()
        onRequest(connection)
    }

    /// Devolve `false` se o hook já tinha saído. Nesse caso, a decisão não chegou a ninguém.
    @discardableResult
    func answer(_ decision: PermissionRequest.Decision, to connection: Connection) -> Bool {
        guard connections[connection.id] != nil else { return false }
        let sent = send(decision.rawValue, to: connection)
        close(connection)
        return sent
    }

    @discardableResult
    private func send(_ line: String, to connection: Connection) -> Bool {
        let bytes = Array((line + "\n").utf8)
        if write(connection.descriptor, bytes, bytes.count) == bytes.count { return true }
        close(connection)
        return false
    }

    private func close(_ connection: Connection) {
        guard connections.removeValue(forKey: connection.id) != nil else { return }
        connection.source?.cancel()
        onClose(connection)
    }
}
