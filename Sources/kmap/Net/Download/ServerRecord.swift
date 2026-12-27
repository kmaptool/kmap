import Foundation

/// The servers that answered in this run. An error status is an answer too.
final class ServerRecord: Sendable {
    private let answered = Locked<Set<String>>([])

    func hasAnswered(_ url: URL) -> Bool { answered.withLock { $0.contains(Self.server(of: url)) } }

    func answerCame(from url: URL) { answered.withLock { _ = $0.insert(Self.server(of: url)) } }

    /// The next download does not wait as long for it, until it answers again.
    func wasGivenUp(_ url: URL) { answered.withLock { _ = $0.remove(Self.server(of: url)) } }

    static func server(of url: URL) -> String { "\(url.host ?? ""):\(url.port ?? 0)" }
}
