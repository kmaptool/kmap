#if !os(Windows)
import Foundation

@testable import kmap

#if canImport(Glibc)
import Glibc
#endif

/// An HTTP/1.1 server on 127.0.0.1. Each connection gets 1 reply and is closed.
final class LoopbackServer: Sendable {
    #if canImport(Glibc)
    private static let stream = Int32(SOCK_STREAM.rawValue)
    #else
    private static let stream = SOCK_STREAM
    #endif

    let port: UInt16
    /// The bytes sent.
    let sent = Locked(0)
    private let isStopped = Locked(false)
    /// Made with the listener, as at a stop there may be no free file or port.
    private let waking: Int32
    /// Signalled when the listener is closed.
    private let ended = DispatchSemaphore(value: 0)

    init(respond: @escaping @Sendable (LoopbackRequest) -> LoopbackReply) throws {
        let fd = try Self.boundSocket()
        do { waking = try Self.boundSocket() } catch {
            close(fd)
            throw error
        }
        guard listen(fd, 128) == 0 else {
            close(fd)
            close(waking)
            throw POSIXError(.EADDRINUSE)
        }
        var address = Self.address(port: 0)
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &length) }
        }
        port = UInt16(bigEndian: address.sin_port)
        let accepting = Thread { [respond, sent, isStopped, ended] in
            defer {
                close(fd)
                ended.signal()
            }
            while true {
                let connection = accept(fd, nil, nil)
                if isStopped.withLock({ $0 }) {
                    if connection >= 0 { close(connection) }
                    return
                }
                if connection < 0 {
                    // A signal, such as the end of a child process, interrupts the wait.
                    if errno == EINTR { continue }
                    return
                }
                // A thread of its own, as a hanging server would hold all those of a shared pool.
                Thread { Self.serve(connection, respond, sent) }.start()
            }
        }
        accepting.start()
    }

    /// On a port of its own.
    private static func boundSocket() throws -> Int32 {
        let fd = socket(AF_INET, stream, 0)
        guard fd >= 0 else { throw POSIXError(.EIO) }
        var address = address(port: 0)
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0 else {
            close(fd)
            throw POSIXError(.EADDRINUSE)
        }
        return fd
    }

    private static func address(port: UInt16) -> sockaddr_in {
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        address.sin_port = port.bigEndian
        return address
    }

    func url(_ path: String) -> URL { URL(string: "http://127.0.0.1:\(port)\(path)")! }

    /// Stops the server, once. The accepting thread closes the listener itself: closed here, its
    /// number could go to the next server, whose requests this one would take.
    func stop() {
        guard
            isStopped.withLock({ was in
                defer { was = true }
                return !was
            })
        else { return }
        // A connection ends the wait for one.
        defer { close(waking) }
        var address = Self.address(port: port)
        _ = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(waking, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        ended.wait()
    }

    private static func serve(_ connection: Int32, _ respond: (LoopbackRequest) -> LoopbackReply, _ total: Locked<Int>)
    {
        defer { close(connection) }
        #if canImport(Darwin)
        var on: Int32 = 1
        setsockopt(connection, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        #endif
        var received = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while received.range(of: Data("\r\n\r\n".utf8)) == nil {
            let count = recv(connection, &buffer, buffer.count, 0)
            if count < 0, errno == EINTR { continue }
            if count <= 0 { return }
            received.append(contentsOf: buffer[0..<count])
        }
        let lines = String(decoding: received, as: UTF8.self).components(separatedBy: "\r\n")
        let first = lines[0].split(separator: " ")
        guard first.count >= 2 else { return }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            headers[line[..<colon].lowercased()] = line[line.index(after: colon)...]
                .trimmingCharacters(in: .whitespaces)
        }
        let request = LoopbackRequest(method: String(first[0]), path: String(first[1]), headers: headers)
        let reply = respond(request)
        guard !reply.isDropped else { return }
        var head = "HTTP/1.1 \(reply.status) Reply\r\n"
        for (name, value) in reply.headers { head += "\(name): \(value)\r\n" }
        head += "Connection: close\r\n\r\n"
        var out = Data(head.utf8)
        if request.method != "HEAD" { out.append(reply.body.prefix(reply.cut ?? reply.body.count)) }
        out.withUnsafeBytes { bytes in
            var sent = 0
            while sent < bytes.count {
                let size = reply.pause > 0 ? min(1 << 16, bytes.count - sent) : bytes.count - sent
                #if canImport(Glibc)
                let count = send(connection, bytes.baseAddress! + sent, size, Int32(MSG_NOSIGNAL))
                #else
                let count = send(connection, bytes.baseAddress! + sent, size, 0)
                #endif
                if count < 0, errno == EINTR { continue }
                if count <= 0 { return }
                sent += count
                total.withLock { $0 += count }
                if reply.pause > 0 { Thread.sleep(forTimeInterval: reply.pause) }
            }
        }
    }
}
#endif
