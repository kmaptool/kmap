import Dispatch
import Foundation

/// As many requests at once to each server as the session has connections. One past them would wait
/// in the session, and its time would run out there.
final class RequestLanes: Sendable {
    private struct Waiting {
        let id: UUID
        let since: DispatchTime
        let timeout: TimeInterval
        let turn: CheckedContinuation<Void, Error>
    }

    private struct Server {
        var running = 0
        var waiting: [Waiting] = []
        var answered: DispatchTime?

        /// When a request has waited for its timeout and the server has answered nobody meanwhile.
        func end(of request: Waiting) -> DispatchTime {
            max(request.since, answered ?? request.since) + request.timeout
        }
    }

    private let atOnce: Int
    private let servers = Locked<[String: Server]>([:])

    init(atOnce: Int) {
        self.atOnce = max(1, atOnce)
    }

    /// Waits for a place, in the order asked. A stop ends the wait, and so does a server silent for
    /// `timeout`: the times of all before it would add up. `leave` is to follow, but for an error.
    func enter(_ url: URL?, timeout: TimeInterval) async throws {
        let server = Self.server(of: url), id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { turn in
                let request = Waiting(id: id, since: .now(), timeout: timeout, turn: turn)
                let answer: Result<Void, Error>? = servers.withLock { servers in
                    // The stop may have come before the wait.
                    if Task.isCancelled { return .failure(URLError(.cancelled)) }
                    if servers[server, default: Server()].running < atOnce {
                        servers[server, default: Server()].running += 1
                        return .success(())
                    }
                    servers[server, default: Server()].waiting.append(request)
                    return nil
                }
                if let answer { turn.resume(with: answer) } else { watch(id, at: server, until: .now() + timeout) }
            }
        } onCancel: {
            take(id, at: server)?.turn.resume(throwing: URLError(.cancelled))
        }
    }

    /// The first in the row takes the place.
    /// - Parameter error: of the request. All but a timeout and a stop tell that the server is
    ///   there, or that nothing is.
    func leave(_ url: URL?, after error: Error?) {
        let server = Self.server(of: url)
        let isAnswer = error.map { !NetworkFault.isOfNetwork($0, oneOf: [.timedOut, .cancelled]) } ?? true
        let next = servers.withLock { servers -> Waiting? in
            guard var row = servers[server] else { return nil }
            if isAnswer { row.answered = .now() }
            let next = row.waiting.isEmpty ? nil : row.waiting.removeFirst()
            if next == nil { row.running -= 1 }
            servers[server] = row.running > 0 ? row : nil
            return next
        }
        next?.turn.resume()
    }

    /// Ends the wait of a request when its time is up, which an answer to another puts off.
    private func watch(_ id: UUID, at server: String, until end: DispatchTime) {
        DispatchQueue.global().asyncAfter(deadline: end) { [self] in
            let later = servers.withLock { servers -> DispatchTime? in
                guard let row = servers[server], let request = row.waiting.first(where: { $0.id == id }) else {
                    return nil
                }
                return row.end(of: request)
            }
            guard let later else { return }
            if later > .now() { return watch(id, at: server, until: later) }
            take(id, at: server)?.turn.resume(throwing: URLError(.timedOut))
        }
    }

    /// Out of the row. Nil where it has its place already, or was taken.
    private func take(_ id: UUID, at server: String) -> Waiting? {
        servers.withLock { servers in
            servers[server]?.waiting.firstIndex { $0.id == id }.flatMap { servers[server]?.waiting.remove(at: $0) }
        }
    }

    private static func server(of url: URL?) -> String { url.map(ServerRecord.server) ?? "" }
}
