import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A URLSession streaming byte ranges into part files, a data task per part. The length of a part
/// file is the only record of its progress.
final class RangeSession: Sendable {
    /// Per request; a whole resource may take a day.
    static let requestTimeout: TimeInterval = 60

    private let session: URLSession
    private let receiver: RangeReceiver
    /// True once the session is invalidated. A task is made under the same lock, since one
    /// made on a dead session aborts the process.
    private let invalidated = Locked(false)

    init(progress: DownloadProgress) {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = Self.requestTimeout
        config.timeoutIntervalForResource = .day
        config.httpMaximumConnectionsPerHost = PartFiles.maxParts
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        receiver = RangeReceiver(progress: progress)
        session = URLSession(configuration: config, delegate: receiver, delegateQueue: nil)
    }

    deinit {
        // URLSession keeps its delegate until invalidated.
        RetiredSessions.cancel(session)
    }

    var isCancelled: Bool { receiver.isCancelled }

    /// Whether 2 `Last-Modified` values are 1 moment. HTTP has 3 spellings of a date, and servers
    /// behind 1 name may differ. Values that are not both dates are compared as text.
    static func sameModification(_ one: String, _ other: String) -> Bool {
        if one == other { return true }
        guard let first = HTTPDate.date(of: one), let second = HTTPDate.date(of: other) else { return false }
        return first == second
    }

    /// The size of the whole file in a `Content-Range` ("bytes 100-199/1000"), where given.
    static func wholeSize(in contentRange: String) -> Int64? {
        contentRange.split(separator: "/", maxSplits: 1).dropFirst().first.flatMap { Int64($0) }
    }

    /// Whether a `Content-Range` ("bytes 100-199/1000") is the `Range` asked ("bytes=100-199"
    /// or "bytes=100-"): it starts there, ends no later, and is of a file of `total` bytes.
    /// An answer it cannot read is taken on trust.
    static func serves(_ contentRange: String, asked range: String, total: Int64? = nil) -> Bool {
        func bounds(_ text: Substring?) -> (from: Int64?, to: Int64?) {
            guard let text else { return (nil, nil) }
            let ends = text.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
            return (ends.first.flatMap { Int64($0) }, ends.count > 1 ? Int64(ends[1]) : nil)
        }
        let asked = bounds(range.split(separator: "=").last)
        guard let servedText = contentRange.split(separator: " ").last else { return true }
        let halves = servedText.split(separator: "/", maxSplits: 1)
        let served = bounds(halves.first)
        guard let askedFrom = asked.from, let servedFrom = served.from else { return true }
        if askedFrom != servedFrom { return false }
        if let askedTo = asked.to, let servedTo = served.to, servedTo > askedTo { return false }
        if let total, halves.count > 1, let servedTotal = Int64(halves[1]), servedTotal != total { return false }
        return true
    }

    func cancel() {
        receiver.markCancelled()
        invalidated.withLock { dead in
            dead = true
            RetiredSessions.cancel(session)
        }
    }

    /// The rest of `part` in 1 request, appended to its file. Without ranges the part starts over.
    func fetch(_ part: RangeSessionPart, from url: URL, ranged: Bool) async throws {
        // A retry sleep can end after `cancel()` invalidated the session, and a task made
        // on a dead session never completes.
        if isCancelled { throw DownloadError.cancelled }
        try Network.ensureOpen(url)
        var request = URLRequest(url: url)
        if ranged {
            request.setValue(
                "bytes=\(part.start + part.written)-\(part.end)",
                forHTTPHeaderField: "Range"
            )
            // The range only of the sized copy: a replaced one comes whole and is detected.
            if let lastModified = part.lastModified { request.setValue(lastModified, forHTTPHeaderField: "If-Range") }
        } else {
            FileTools.removeIfPresent(part.url)
        }

        Paths.ensure(part.url.deletingLastPathComponent())
        let handle = try FileTools.openForWriting(part.url)

        guard let task = invalidated.withLock({ dead in dead ? nil : session.dataTask(with: request) }) else {
            try? handle.close()
            throw DownloadError.cancelled
        }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                // Known to the receiver before the first byte can arrive.
                receiver.expect(
                    task,
                    part: part.index,
                    total: part.total,
                    lastModified: part.lastModified,
                    into: handle,
                    resuming: continuation
                )
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }
}
