import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The requests of 1 download, each streaming a byte range into its part file. The length of a part
/// file is the only record of its progress.
final class RangeSession: Sendable {
    /// Per request; a whole resource may take a day.
    static let requestTimeout: TimeInterval = 60

    static let receiver = RangeReceiver()

    /// 1 for all downloads, for the life of the process. On Linux and Windows each session keeps
    /// files open after its end, and one that is freed corrupts memory with the libcurl of
    /// Ubuntu 26.04.
    static let connections: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = requestTimeout
        config.timeoutIntervalForResource = .day
        // Each download has its own number. A request that waits in the session times out there,
        // though no request was sent. The number is an Int32 to curl on Windows.
        config.httpMaximumConnectionsPerHost = Int(Int32.max)
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        return URLSession(configuration: config, delegate: receiver, delegateQueue: receiver.queue)
    }()

    private let progress: DownloadProgress
    /// Those in flight, by number. Nil once cancelled.
    private let running = Locked<[Int: URLSessionTask]?>([:])

    init(progress: DownloadProgress) {
        self.progress = progress
    }

    var isCancelled: Bool { running.withLock { $0 == nil } }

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
    /// or "bytes=100-"): it starts there and ends no later. An answer that does not parse is taken on
    /// trust.
    static func serves(_ contentRange: String, asked range: String) -> Bool {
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
        return true
    }

    func cancel() {
        let stopped = running.withLock { running in
            defer { running = nil }
            return running ?? [:]
        }
        for task in stopped.values { Self.receiver.stop(task, with: DownloadError.cancelled) }
    }

    /// The rest of `part` in 1 request, appended to its file. Without ranges the part starts over.
    func fetch(_ part: RangeSessionPart, from url: URL, ranged: Bool) async throws {
        // A retry sleep can end after `cancel()`.
        if isCancelled { throw DownloadError.cancelled }
        try Network.ensureOpen(url)
        try Paths.make(part.url.deletingLastPathComponent())
        let handle = try FileTools.openForWriting(part.url, appending: ranged)
        // Whatever size the folder has for it.
        let written = Int64(try handle.offset())
        var request = URLRequest(url: url)
        request.setValue(RemoteProbe.identity, forHTTPHeaderField: "Accept-Encoding")
        if ranged {
            request.setValue("bytes=\(part.start + written)-\(part.end)", forHTTPHeaderField: "Range")
            // The range only of the sized copy: a replaced one comes whole and is detected.
            if let lastModified = part.lastModified { request.setValue(lastModified, forHTTPHeaderField: "If-Range") }
        }

        let task = Self.connections.dataTask(with: request), number = task.taskIdentifier
        Self.receiver.expect(task, of: part, progress, into: handle, room: part.length - written)
        let isWanted = running.withLock { running in
            running?[number] = task
            return running != nil
        }
        defer { running.withLock { $0?[number] = nil } }
        if !isWanted { Self.receiver.stop(task, with: DownloadError.cancelled) }
        try await withTaskCancellationHandler {
            try await Self.receiver.end(of: task) { task.resume() }
        } onCancel: {
            Self.receiver.stop(task, with: URLError(.cancelled))
        }
    }
}
