import Foundation

/// The time a download goes on without a byte, as a restarting router is away for minutes. A server
/// that never answered in this run, was waited for in vain, or returns errors is given up after a
/// few tries. A pause set by the server is kept where it fits in the time.
struct RetryPatience {
    static let tries = 8
    static let longest = Duration.seconds(300)
    static let triesBeforeAnswer = 3
    /// For a server given up before. A try that hangs takes longer, and is the last.
    static let longestAfterGivenUp = Duration.seconds(15)

    /// In a row, without a byte.
    private(set) var failures = 0

    /// In seconds.
    var pause: Int { max(Retry.pause(after: failures), pauseAsked) }

    private let server: ServerRecord
    private let url: URL
    /// Tries after answers with an error.
    private let refusalsBorne: Int
    private var refusals = 0
    /// In seconds.
    private var pauseAsked = 0
    /// Tries whose bytes were lost, as the file comes only from the start.
    private var restarts = 0
    /// Whether the server has answered in this run, even if another download has given it up since.
    private var isKnown: Bool
    /// By a clock that stops while the computer sleeps.
    private var since: SuspendingClock.Instant
    /// The last failure.
    private var failed: SuspendingClock.Instant?
    /// Whether the server sent other files during the last try.
    private var othersWereSent = false

    init(with server: ServerRecord, of url: URL, refusals: Int = tries, at now: SuspendingClock.Instant = .now) {
        self.server = server
        self.url = url
        refusalsBorne = refusals
        isKnown = server.hasAnswered(url)
        since = now
    }

    mutating func bytesCame(at now: SuspendingClock.Instant = .now) {
        isKnown = true
        failures = 0
        refusals = 0
        since = now
    }

    /// The next try begins without the bytes of this one. The server is there, but the tries are
    /// counted.
    mutating func bytesWereLost(at now: SuspendingClock.Instant = .now) {
        isKnown = true
        restarts += 1
        since = now
    }

    /// Bytes of the other parts of the file: the server is there, and may allow fewer connections.
    /// The pauses still grow.
    mutating func othersCame(at now: SuspendingClock.Instant = .now) {
        refusals = 0
        since = now
    }

    /// Whether to try again after another failure.
    mutating func goesOn(after error: Error, at now: SuspendingClock.Instant = .now) -> Bool {
        let othersAreSent = server.broughtBytes(url, after: max(failed ?? since, since))
        defer { othersWereSent = othersAreSent }
        failed = now
        failures += 1
        if DownloadError.isAnswer(error) {
            server.answerCame(from: url)
            refusals += 1
        }
        isKnown = isKnown || server.hasAnswered(url)
        let waited = since.duration(to: now)
        let most = isKnown || !server.isGivenUp(url) ? Self.longest : Self.longestAfterGivenUp
        // A pause that does not fit in the time does not end the download earlier.
        let asked = DownloadError.retryAfter(error) ?? 0
        pauseAsked = waited + .seconds(asked) < most ? asked : 0
        if refusals > refusalsBorne || restarts > Self.tries { return false }
        guard isKnown else { return failures <= Self.triesBeforeAnswer && waited < most }
        if waited < most { return true }
        if DownloadError.isAnswer(error) { return false }
        // Where the server sends other files, only this one is lost. Files sent before the last try
        // do not count, as in an outage all stop, but not at the same moment.
        guard othersAreSent else {
            server.wasGivenUp(url)
            return false
        }
        // A try begun in an outage may fail after its end. Then there is another.
        if othersWereSent { server.wasLost(only: url) }
        return !othersWereSent
    }
}
