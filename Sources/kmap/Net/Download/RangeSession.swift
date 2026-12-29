import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The requests of 1 download, each for a byte range of its part file. The length of a part file is
/// the only record of its progress.
final class RangeSession: Sendable {
    /// Per request. A whole resource may take a day.
    static let requestTimeout: TimeInterval = 60

    static let receiver = RangeReceiver()

    /// 1 for all downloads, never freed. On Linux and Windows each session keeps files open after
    /// its end, and a freed one corrupts memory with the libcurl of Ubuntu 26.04.
    static let connections: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = requestTimeout
        config.timeoutIntervalForResource = .day
        // Not limited here, as a request that waits in the session times out before it is sent.
        // Each download has its own limit. The number is an Int32 in curl on Windows.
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

    func cancel() {
        let stopped = running.withLock { running in
            defer { running = nil }
            return running ?? [:]
        }
        for task in stopped.values { Self.receiver.stop(task, with: DownloadError.cancelled) }
    }

    /// The rest of `part` in 1 request, appended to its file. Without ranges the part starts over.
    /// - Parameter arrived: called at each arrival of bytes.
    func fetch(
        _ part: RangeSessionPart,
        from url: URL,
        ranged: Bool,
        arrived: @escaping @Sendable () -> Void = {}
    ) async throws {
        // A retry sleep can end after `cancel()`.
        if isCancelled { throw DownloadError.cancelled }
        try Network.ensureOpen(url)
        try Folders.make(part.url.deletingLastPathComponent())
        let handle = try FileTools.openForWriting(part.url, appending: ranged)
        // By the handle, as the size in the folder may be out of date.
        let written = Int64(try handle.offset())
        var request = URLRequest(url: url)
        request.setValue(RemoteProbe.identity, forHTTPHeaderField: "Accept-Encoding")
        if ranged {
            request.setValue("bytes=\(part.start + written)-\(part.end)", forHTTPHeaderField: "Range")
            // A range only of the probed copy: a new one comes whole and is detected.
            if let lastModified = part.lastModified { request.setValue(lastModified, forHTTPHeaderField: "If-Range") }
        }

        let task = Self.connections.dataTask(with: request), number = task.taskIdentifier
        Self.receiver.expect(task, of: part, progress, into: handle, room: part.length - written, arrived: arrived)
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
