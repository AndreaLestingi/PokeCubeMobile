import Foundation
import Darwin
import PokeCubeProtocol

/// Blocking POSIX TCP stream with bounded connect time and a 1 s read poll.
/// Errors are typed only; the host, resolved addresses and errno text are never exposed.
final class TCPStream: ByteStream {
    private var fd: Int32 = -1

    init(host: String, port: UInt16, connectTimeoutMs: Int32 = 10_000) throws {
        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = SOCK_STREAM
        hints.ai_protocol = IPPROTO_TCP
        var list: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, String(port), &hints, &list) == 0, let first = list else { throw TransportError.resolve }
        defer { freeaddrinfo(list) }
        var cursor: UnsafeMutablePointer<addrinfo>? = first
        while let info = cursor {
            cursor = info.pointee.ai_next
            let candidate = Darwin.socket(info.pointee.ai_family, info.pointee.ai_socktype, info.pointee.ai_protocol)
            guard candidate >= 0 else { continue }
            var one: Int32 = 1
            _ = setsockopt(candidate, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
            _ = setsockopt(candidate, IPPROTO_TCP, TCP_NODELAY, &one, socklen_t(MemoryLayout<Int32>.size))
            if Self.connect(candidate, info.pointee.ai_addr, info.pointee.ai_addrlen, timeoutMs: connectTimeoutMs) {
                fd = candidate
                return
            }
            Darwin.close(candidate)
        }
        throw TransportError.connect
    }

    private static func connect(_ socket: Int32, _ address: UnsafeMutablePointer<sockaddr>?, _ length: socklen_t, timeoutMs: Int32) -> Bool {
        guard let address else { return false }
        let flags = fcntl(socket, F_GETFL, 0)
        guard flags >= 0, fcntl(socket, F_SETFL, flags | O_NONBLOCK) >= 0 else { return false }
        if Darwin.connect(socket, address, length) != 0 {
            guard errno == EINPROGRESS else { return false }
            var poller = pollfd(fd: socket, events: Int16(POLLOUT), revents: 0)
            guard poll(&poller, 1, timeoutMs) == 1 else { return false }
            var error: Int32 = 0
            var size = socklen_t(MemoryLayout<Int32>.size)
            guard getsockopt(socket, SOL_SOCKET, SO_ERROR, &error, &size) == 0, error == 0 else { return false }
        }
        return fcntl(socket, F_SETFL, flags) >= 0
    }

    func write(_ bytes: [UInt8]) async throws {
        guard fd >= 0 else { throw TransportError.closed }
        var sent = 0
        while sent < bytes.count {
            var poller = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
            guard poll(&poller, 1, 10_000) == 1 else { throw TransportError.timeout }
            let count = bytes.withUnsafeBytes { raw in
                Darwin.send(fd, raw.baseAddress! + sent, bytes.count - sent, 0)
            }
            if count < 0 {
                if errno == EINTR || errno == EAGAIN { continue }
                throw TransportError.io
            }
            sent += count
        }
    }

    func read(max: Int) async throws -> [UInt8] {
        guard fd >= 0 else { throw TransportError.closed }
        var poller = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        let ready = poll(&poller, 1, 1_000)
        if ready == 0 { return [] }
        guard ready > 0 else {
            if errno == EINTR { return [] }
            throw TransportError.io
        }
        var buffer = [UInt8](repeating: 0, count: Swift.max(1, Swift.min(max, 65536)))
        let count = buffer.withUnsafeMutableBytes { raw in Darwin.recv(fd, raw.baseAddress, raw.count, 0) }
        if count == 0 { throw TransportError.closed }
        if count < 0 {
            if errno == EINTR || errno == EAGAIN { return [] }
            throw TransportError.io
        }
        return Array(buffer.prefix(count))
    }

    /// Polite client disconnect: half-close, then release. Java protocol has no quit packet.
    func close() {
        guard fd >= 0 else { return }
        _ = shutdown(fd, SHUT_RDWR)
        Darwin.close(fd)
        fd = -1
    }
    deinit { close() }
}
