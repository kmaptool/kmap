import Foundation

/// The behaviour of the servers in this run.
final class ServerRecord: Sendable {
    private enum State {
        /// With an error status too.
        case answered
        /// Waited for in vain. Only bytes of a file change this, as a server may give the size of a
        /// file and send nothing.
        case givenUp
    }

    private struct Server {
        var state: State?
        var bytes: SuspendingClock.Instant?
    }

    private let servers = Locked<[String: Server]>([:])
    /// Files that did not come while the server sent others.
    private let lost = Locked<Set<URL>>([])

    static func server(of url: URL) -> String { "\(url.host ?? ""):\(url.port ?? 0)" }

    func hasAnswered(_ url: URL) -> Bool { self[url].state == .answered }

    func isGivenUp(_ url: URL) -> Bool { self[url].state == .givenUp }

    /// Whether a request brought bytes after this moment.
    func broughtBytes(_ url: URL, after moment: SuspendingClock.Instant) -> Bool {
        self[url].bytes.map { $0 > moment } ?? false
    }

    /// Whether the error concerns this file only: the server refuses it, or hangs on it and sends
    /// the others.
    func isLost(only url: URL, by error: Error) -> Bool {
        if DownloadError.isOfTheFile(error) { return true }
        return !DownloadError.isAnswer(error) && NetworkFault.isPassing(error) && lost.withLock { $0.contains(url) }
    }

    func answerCame(from url: URL) {
        change(url) { if $0.state == nil { $0.state = .answered } }
    }

    /// A request with its answer recorded, an error status too.
    func noting<T>(_ url: URL, _ request: () async throws -> T) async throws -> T {
        do {
            let answer = try await request()
            answerCame(from: url)
            return answer
        } catch {
            if DownloadError.isAnswer(error) { answerCame(from: url) }
            throw error
        }
    }

    func bytesCame(from url: URL, at now: SuspendingClock.Instant = .now) {
        change(url) { $0 = Server(state: .answered, bytes: max(now, $0.bytes ?? now)) }
    }

    func wasLost(only url: URL) { lost.withLock { _ = $0.insert(url) } }

    /// The next download waits less for it.
    func wasGivenUp(_ url: URL) { change(url) { $0.state = .givenUp } }

    /// Gives up a server that has never answered.
    func wasSilent(_ url: URL) {
        change(url) { if $0.state == nil { $0.state = .givenUp } }
    }

    private subscript(url: URL) -> Server { servers.withLock { $0[Self.server(of: url)] ?? Server() } }

    private func change(_ url: URL, _ body: (inout Server) -> Void) {
        servers.withLock { body(&$0[Self.server(of: url), default: Server()]) }
    }
}
