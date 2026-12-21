import Darwin
import EspressoCore
import Foundation

/// Answers the `espresso` command over a Unix socket only this user can open.
/// Traffic is a few short lines, so it all runs on the main queue.
@MainActor
final class CommandServer {
    /// Handles a request. For `.hold`, the connection id identifies the hold.
    typealias Handler = (Request, UUID) -> Reply

    private final class Connection {
        let fd: Int32
        let source: DispatchSourceRead
        var buffer = Data()
        init(fd: Int32, source: DispatchSourceRead) {
            self.fd = fd
            self.source = source
        }
    }

    private let handler: Handler
    private let onClose: (UUID) -> Void
    private var listener: DispatchSourceRead?
    private var connections: [UUID: Connection] = [:]

    init(handler: @escaping Handler, onClose: @escaping (UUID) -> Void) {
        self.handler = handler
        self.onClose = onClose
    }

    static func anotherInstanceIsRunning() -> Bool {
        guard let fd = UnixSocket.connect(to: AppPaths.socket.path) else { return false }
        close(fd)
        return true
    }

    func start() throws {
        try FileManager.default.createDirectory(at: AppPaths.support, withIntermediateDirectories: true)
        let fd = try UnixSocket.listen(at: AppPaths.socket.path)
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.accept(fd) } }
        source.setCancelHandler { close(fd) }
        source.resume()
        listener = source
    }

    func stop() {
        guard listener != nil else { return }
        listener?.cancel()
        listener = nil
        unlink(AppPaths.socket.path)
    }

    private func accept(_ listening: Int32) {
        let fd = Darwin.accept(listening, nil, nil)
        guard fd >= 0 else { return }
        var uid: uid_t = 0, gid: gid_t = 0
        guard getpeereid(fd, &uid, &gid) == 0, uid == getuid() else { close(fd); return }
        UnixSocket.configure(fd)
        _ = fcntl(fd, F_SETFL, O_NONBLOCK)

        let id = UUID()
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.read(id) } }
        source.setCancelHandler { close(fd) }
        connections[id] = Connection(fd: fd, source: source)
        source.resume()
    }

    private func read(_ id: UUID) {
        guard let connection = connections[id] else { return }
        var chunk = [UInt8](repeating: 0, count: 4096)
        let count = Darwin.read(connection.fd, &chunk, chunk.count)
        if count < 0, errno == EAGAIN || errno == EINTR { return }
        guard count > 0 else { drop(id); return }
        connection.buffer.append(contentsOf: chunk[0..<count])
        while let newline = connection.buffer.firstIndex(of: 0x0A) {
            let line = Data(connection.buffer[..<newline])
            connection.buffer = Data(connection.buffer[(newline + 1)...])
            let reply: Reply
            if let request = try? Wire.decode(Request.self, from: line) {
                reply = handler(request, id)
            } else {
                reply = Reply(ok: false, error: "Espresso didn't understand that request.")
            }
            if let data = try? Wire.encode(reply) { _ = UnixSocket.write(data, to: connection.fd) }
        }
        if connection.buffer.count > Wire.maximumLine { drop(id) }
    }

    private func drop(_ id: UUID) {
        guard let connection = connections.removeValue(forKey: id) else { return }
        connection.source.cancel()
        onClose(id)
    }
}
