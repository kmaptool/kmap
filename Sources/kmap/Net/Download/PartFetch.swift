import Foundation

/// The tries of 1 part of a download.
struct PartFetch: Sendable {
    /// Tries of a part answered without its range before the server is taken to ignore them.
    private static let rangeRetries = 2

    /// Failures in a row without a byte before a redirected address is left. macOS may lose the
    /// bytes of 1 dropped connection.
    private static let fruitlessTries = 2

    /// Clean answers in a row that bring no byte before a part is given up as short.
    private static let fruitlessAnswers = 3

    let session: RangeSession
    let progress: DownloadProgress
    let server: ServerRecord
    let log: Log
    /// After so many failures in a row.
    let pause: @Sendable (Int) async throws -> Void

    /// Fetches one part, resuming where it stopped for as long as it makes progress.
    /// - Parameter first: where `url` led a moment ago. From `url` another copy may be served, so
    ///   the address is left only when it is of no use.
    func fetch(_ part: RangeSessionPart, from url: URL, first: URL, ranges: RangeSupport) async throws {
        var address = first
        var patience = RetryPatience(with: server, of: url)
        // Proxies of a mirror may differ, 1 ignoring ranges: asked again before the part is
        // dropped.
        var ignored = 0
        var fruitless = 0
        var others = progress.received(besides: part.index)
        while true {
            let before = ranges == .none ? 0 : part.written
            var failure: Error?
            do { try await session.fetch(part, from: address, ranged: ranges != .none) } catch { failure = error }
            // Bytes arrived, so the counts start again; not without ranges, where the next try
            // starts over from the top.
            if part.written > before {
                if ranges == .none { patience.bytesWereLost() } else { patience.bytesCame() }
                fruitless = 0
                ignored = 0
            }
            guard let error = failure else {
                // A proxy may cut a clean answer short: asked again from there while bytes arrive.
                // The assembly reports a part still short.
                guard ranges != .none, part.written < part.length else { return }
                if part.written > before { continue }
                address = url
                fruitless += 1
                if fruitless >= Self.fruitlessAnswers { return }
                try await pause(fruitless)
                continue
            }
            if Task.isCancelled { throw error }
            if case DownloadError.rangesIgnored = error, ranges == .promised, ignored < Self.rangeRetries {
                ignored += 1
                address = url
                try await pause(ignored)
                continue
            }
            let written = part.written
            // Every byte is on disk: a drop after the last one is not a failure.
            if written >= part.length, NetworkFault.isOfNetwork(error) { return }
            if address != url, NetworkFault.isOfAddress(error) || patience.failures + 1 >= Self.fruitlessTries {
                address = url
                // It has not failed itself.
                if !NetworkFault.isPassing(error) { continue }
            }
            let received = progress.received(besides: part.index)
            if received > others { patience.othersCame() }
            others = received
            guard patience.goesOn(after: error), NetworkFault.isPassing(error) else { throw error }
            // Without ranges the part starts over, and so does its count.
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
            try await pause(patience.failures)
        }
    }
}
