import Foundation

/// How long a download goes on without a byte: a router that starts again is away for minutes. A server
/// that never answered in this run, or was waited for in vain, is given up after a few tries, and so is
/// one that answers with errors.
struct RetryPatience {
    static let tries = 8
    static let longest = Duration.seconds(300)
    static let triesBeforeAnswer = 3

    /// In a row, without a byte.
    private(set) var failures = 0

    private let server: ServerRecord
    private let url: URL
    /// Tries after answers with an error.
    private let refusalsBorne: Int
    private var refusals = 0
    /// Tries whose bytes were of no use, as the file comes only from the top.
    private var restarts = 0
    /// Whether the server has answered, though another download may have given it up since.
    private var isKnown: Bool
    /// By a clock that stands while the computer sleeps.
    private var since: SuspendingClock.Instant

    init(with server: ServerRecord, of url: URL, refusals: Int = tries, at now: SuspendingClock.Instant = .now) {
        self.server = server
        self.url = url
        refusalsBorne = refusals
        isKnown = server.hasAnswered(url)
        since = now
    }

    mutating func bytesCame(at now: SuspendingClock.Instant = .now) {
        answerCame()
        failures = 0
        refusals = 0
        since = now
    }

    /// Bytes that the next try begins without. The server is there, but the tries are counted.
    mutating func bytesWereLost(at now: SuspendingClock.Instant = .now) {
        answerCame()
        restarts += 1
        since = now
    }

    /// Bytes of the other parts of the file: the server is there, and may allow fewer connections.
    /// The pauses go on growing.
    mutating func othersCame(at now: SuspendingClock.Instant = .now) {
        refusals = 0
        since = now
    }

    /// Whether to try again after one more failure.
    mutating func goesOn(after error: Error, at now: SuspendingClock.Instant = .now) -> Bool {
        failures += 1
        if DownloadError.isAnswer(error) {
            answerCame()
            refusals += 1
        }
        if refusals > refusalsBorne || restarts > Self.tries { return false }
        isKnown = isKnown || server.hasAnswered(url)
        guard isKnown else { return failures <= Self.triesBeforeAnswer }
        if since.duration(to: now) < Self.longest { return true }
        if !DownloadError.isAnswer(error) { server.wasGivenUp(url) }
        return false
    }

    private mutating func answerCame() {
        server.answerCame(from: url)
        isKnown = true
    }
}
