import Foundation

/// The tries of 1 part of a download.
struct PartFetch: Sendable {
    /// Answers without the requested range before ranges count as unsupported.
    private static let rangeRetries = 2

    /// Failures in a row without a byte before a redirected address is dropped. macOS may lose the
    /// bytes of 1 dropped connection.
    private static let fruitlessTries = 2

    /// Answers in a row without an error or a byte before a part is given up as short.
    private static let fruitlessAnswers = 3

    let session: RangeSession
    let progress: DownloadProgress
    let server: ServerRecord
    let log: Log
    /// Takes seconds.
    let pause: @Sendable (Int) async throws -> Void

    /// Fetches a part, resuming while it makes progress.
    /// - Parameter first: the address that `url` led to. `url` may lead to another copy, so it is
    ///   used again only when that address fails.
    func fetch(_ part: RangeSessionPart, from url: URL, first: URL, ranges: RangeSupport) async throws {
        var address = first
        var patience = RetryPatience(with: server, of: url)
        // Proxies of a mirror may differ, and 1 may ignore ranges, so a part is retried before it
        // is dropped.
        var ignored = 0
        var fruitless = 0
        var others = progress.received(besides: part.index)
        while true {
            let before = ranges == .none ? 0 : part.written
            var failure: Error?
            do {
                try await session.fetch(part, from: address, ranged: ranges != .none) { server.bytesCame(from: url) }
            } catch { failure = error }
            // Bytes arrived, so the counts start again. Not without ranges, where the next try
            // starts from the beginning.
            if part.written > before {
                if ranges == .none { patience.bytesWereLost() } else { patience.bytesCame() }
                fruitless = 0
                ignored = 0
            }
            guard let error = failure else {
                // A proxy may cut an answer short without an error, so the rest is requested while
                // bytes arrive. A part still short is reported at the join.
                guard ranges != .none, part.written < part.length else { return }
                if part.written > before { continue }
                address = url
                fruitless += 1
                if fruitless >= Self.fruitlessAnswers { return }
                try await pause(Retry.pause(after: fruitless))
                continue
            }
            if Task.isCancelled { throw error }
            if case DownloadError.rangesIgnored = error, ranges == .promised, ignored < Self.rangeRetries {
                ignored += 1
                address = url
                try await pause(Retry.pause(after: ignored))
                continue
            }
            let written = part.written
            // Every byte is on disk, so a later drop is not a failure.
            if written >= part.length, NetworkFault.isOfNetwork(error) { return }
            if address != url, NetworkFault.isOfAddress(error) || patience.failures + 1 >= Self.fruitlessTries {
                address = url
                if !NetworkFault.isPassing(error) { continue }
            }
            let received = progress.received(besides: part.index)
            if received > others { patience.othersCame() }
            others = received
            guard patience.goesOn(after: error), NetworkFault.isPassing(error) else { throw error }
            // Without ranges the part and its count start over.
            if ranges == .none { progress.restartPart(part.index) }
            if patience.failures == 1, DownloadError.isAnswer(error) {
                log.warn("\(url.lastPathComponent): \(ErrorWords.of(error)) — repeating the request")
            } else if patience.failures == 1, ranges == .none {
                log.warn("connection dropped — starting the download over")
            } else if patience.failures == 1 {
                log.warn(
                    "connection dropped with \(Fmt.bytes(part.length - written))"
                        + " left of part \(part.index + 1) — picking it up again"
                )
            }
            try await pause(patience.pause)
        }
    }
}
