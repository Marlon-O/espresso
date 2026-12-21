import Darwin
import Foundation

public enum UnixSocket {
    public static func connect(to path: String) -> Int32? {
        guard let fd = open() else { return nil }
        let result = withAddress(path) { Darwin.connect(fd, $0, $1) }
        guard result == 0 else { close(fd); return nil }
        return fd
    }

    /// Replaces any stale socket file. The new one is readable by its owner only.
    public static func listen(at path: String) throws -> Int32 {
        guard let fd = open() else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
        unlink(path)
        let previous = umask(0o177)
        let bound = withAddress(path) { Darwin.bind(fd, $0, $1) }
        let code = errno
        umask(previous)
        guard bound == 0, Darwin.listen(fd, 16) == 0 else {
            close(fd)
            throw POSIXError(.init(rawValue: bound == 0 ? errno : code) ?? .EIO)
        }
        return fd
    }

    /// Child processes must not inherit the socket, or a hold would outlive its
    /// owner. Writing to a closed connection must not kill the process.
    public static func configure(_ fd: Int32) {
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
    }

    public static func write(_ data: Data, to fd: Int32) -> Bool {
        data.withUnsafeBytes { bytes in
            var sent = 0
            while sent < bytes.count {
                let count = Darwin.write(fd, bytes.baseAddress! + sent, bytes.count - sent)
                if count < 0 {
                    if errno == EINTR { continue }
                    return false
                }
                sent += count
            }
            return true
        }
    }

    public static func readLine(from fd: Int32) -> Data? {
        var line = Data()
        var byte: UInt8 = 0
        while line.count <= Wire.maximumLine {
            let count = Darwin.read(fd, &byte, 1)
            if count < 0, errno == EINTR { continue }
            guard count == 1 else { return nil }
            if byte == 0x0A { return line }
            line.append(byte)
        }
        return nil
    }

    private static func open() -> Int32? {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        configure(fd)
        return fd
    }

    private static func withAddress(_ path: String, _ body: (UnsafePointer<sockaddr>, socklen_t) -> Int32) -> Int32 {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else {
            errno = ENAMETOOLONG
            return -1
        }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
    }
}
