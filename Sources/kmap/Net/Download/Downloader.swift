import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Downloads a file over several connections and resumes the `.partN` files of an earlier run. The
/// ranges go through a `RangeSession`, the files are `PartFiles`.
final class Downloader: Sendable {
    /// The default number.
    static let connections = 4

    let progress = DownloadProgress()

    private let log: Log

    let server: ServerRecord

    /// Takes seconds.
    private let pause: @Sendable (Int) async throws -> Void

    private let session: RangeSession
    private let parts: PartFetch

    /// - Parameter server: shared by the downloads of 1 run.
    init(
        log: Log,
        server: ServerRecord = ServerRecord(),
        pause: @escaping @Sendable (Int) async throws -> Void = Retry.wait
    ) {
        self.log = log
        self.server = server
        self.pause = pause
        session = RangeSession(progress: progress)
        parts = PartFetch(session: session, progress: progress, server: server, log: log, pause: pause)
    }

    var wasCancelled: Bool { session.isCancelled }

    func cancel() { session.cancel() }

    /// Resumes the `.partN` files of an earlier run. With `lockHeld` the caller already has
    /// `holdingDownload(of:)`, and a 2nd hold would wait for itself.
    /// - Returns: what the server reported of the file.
    @discardableResult
    func download(
        url: URL,
        to destination: URL,
        connections: Int,
        lockHeld: Bool = false
    ) async throws -> RemoteInfo {
        let lock = lockHeld ? nil : try await holdingDownload(of: destination)
        defer { withExtendedLifetime(lock) {} }
        do {
            return try await restartingIfChanged(url: url, to: destination, connections: connections)
        } catch DownloadError.rangesIgnored {
            // Start over on 1 connection.
            log.warn("the requested part of the file was not received — restarting on 1 connection")
            try PartFiles(destination: destination).discard()
            return try await download(
                url: url,
                to: destination,
                connections: 1,
                ranges: RangeSupport.none
            )
        }
    }

    /// Waits while another kmap process downloads the same file.
    func holdingDownload(of destination: URL) async throws -> HeldLock {
        try await DownloadLock.hold(for: destination, log: log) { wasCancelled }
    }

    /// Bytes `start..<start + count` of a copy of the file, resuming a part file. The server must
    /// support ranges. `locking` is false where nothing else writes `destination`.
    func download(
        url: URL,
        from start: Int64,
        count: Int64,
        of copy: RemoteCopy = RemoteCopy(),
        to destination: URL,
        locking: Bool = true
    ) async throws {
        // In a damaged index the end of a range may overflow.
        guard start >= 0, count > 0, start <= Int64.max - count else {
            throw DownloadError.io("\(url.lastPathComponent): no such range as \(count) bytes from \(start)")
        }
        try Folders.make(destination.deletingLastPathComponent())
        // 2 kmaps would append to 1 part, so one waits and then finds it done.
        let lock = locking ? try await holdingDownload(of: destination) : nil
        defer { withExtendedLifetime(lock) {} }
        if FileTools.size(of: destination) == count { return }
        let part = RangeSessionPart(
            index: 0,
            start: start,
            end: start + count - 1,
            url: PartFiles(destination: destination).part(0),
            copy: copy
        )
        if part.written > part.length { FileTools.removeIfPresent(part.url) }
        progress.begin(total: count, partTotals: [count], alreadyOnDisk: part.written)
        progress.seedPart(0, bytes: part.written)
        progress.setStage("downloading")
        // Resumed inside while answers bring bytes. A stopped run may have left the whole part.
        if part.written < part.length {
            do {
                try await parts.fetch(part, from: url, first: url, ranges: .promised)
            } catch DownloadError.changedMeanwhile {
                FileTools.removeIfPresent(part.url)
                throw DownloadError.changedMeanwhile
            }
        }
        try Task.checkCancellation()
        let got = part.written
        guard got == count else {
            FileTools.removeIfPresent(part.url)
            throw DownloadError.wrongLength(expected: count, got: got)
        }
        FileTools.removeIfPresent(destination)
        try FileTools.move(part.url, to: destination)
    }

    /// Started over where the copy on the server was replaced meanwhile. Servers behind 1 name may
    /// date 1 file differently, so after the 2nd time it is requested in 1 answer.
    private func restartingIfChanged(url: URL, to destination: URL, connections: Int) async throws -> RemoteInfo {
        let name = destination.lastPathComponent
        for warning in ["restarting", "restarting on 1 connection"] {
            do {
                return try await download(url: url, to: destination, connections: connections, ranges: nil)
            } catch DownloadError.changedMeanwhile {
                // The parts are of the old copy. The next probe gives the size of the new one.
                log.warn("\(name) changed on the server during the download — \(warning)")
                try PartFiles(destination: destination).discard()
            }
        }
        return try await download(url: url, to: destination, connections: 1, ranges: RangeSupport.none)
    }

    /// - Parameter ranges: Overrides those of the probe; nil trusts the probe.
    private func download(
        url: URL,
        to destination: URL,
        connections: Int,
        ranges: RangeSupport?
    ) async throws -> RemoteInfo {
        progress.setStage("probing")
        var info = try await probe(url)
        if let ranges { info.ranges = ranges }

        // An empty part is never fetched, and its file never made.
        let partCount =
            info.ranges != .none ? max(1, min(connections, PartFiles.maxParts, Int(min(info.size, Int64(Int.max))))) : 1
        if info.ranges == .none && connections > 1 {
            log.warn("server will not serve byte ranges — falling back to a single connection")
        }

        try Folders.make(destination.deletingLastPathComponent())
        let files = PartFiles(destination: destination)
        // Without ranges nothing can be resumed: the server sends the file from the start.
        if info.ranges == .none { try files.discard() }

        let copy = RemoteCopy(size: info.size)
        // Contiguous ranges, the last one taking the remainder.
        let chunk = info.size / Int64(partCount)
        var plan: [RangeSessionPart] = []
        for i in 0..<partCount {
            let start = Int64(i) * chunk
            let end = (i == partCount - 1) ? info.size - 1 : start + chunk - 1
            plan.append(
                RangeSessionPart(
                    index: i,
                    start: start,
                    end: end,
                    url: files.part(i),
                    copy: copy,
                    lastModified: info.lastModified
                )
            )
        }
        // The bytes of such a download are not resumed later, as they may be of a page in its
        // place.
        if info.ranges != .none {
            try files.keepLayout(size: info.size, count: partCount, lastModified: info.lastModified)
        }

        let onDisk = files.held(of: plan)
        let alreadyOnDisk = onDisk.reduce(0, +)

        progress.begin(total: info.size, partTotals: plan.map(\.length), alreadyOnDisk: alreadyOnDisk)
        for part in plan { progress.seedPart(part.index, bytes: onDisk[part.index]) }

        if alreadyOnDisk > 0 {
            log.append("resuming — \(Fmt.bytes(alreadyOnDisk)) of \(Fmt.bytes(info.size)) already on disk")
        }
        progress.setStage("downloading")

        // The parts run concurrently. The first failure cancels the rest.
        let first = info.finalURL
        let ranges = info.ranges
        try await withThrowingTaskGroup(of: Void.self) { group in
            for part in plan where onDisk[part.index] < part.length {
                group.addTask { [parts] in
                    try await parts.fetch(part, from: url, first: first, ranges: ranges)
                }
            }
            for try await _ in group {}
        }

        try Task.checkCancellation()

        progress.setStage("assembling")
        try files.assemble(plan, shouldStop: { Task.isCancelled })
        FileTools.removeIfPresent(files.layout)
        return info
    }

    /// As patient with an outage as the download itself, as one may begin between 2 files of a
    /// source. A server that returns errors is tried only a few times.
    private func probe(_ url: URL) async throws -> RemoteInfo {
        var patience = RetryPatience(
            with: server,
            of: url,
            refusals: Retry.tries
        )
        while true {
            do {
                let info = try await RemoteProbe.info(of: url)
                server.answerCame(from: url)
                return info
            } catch {
                if Task.isCancelled { throw error }
                let mayTry = patience.goesOn(after: error)
                guard mayTry, NetworkFault.isPassing(error) else { throw error }
                if patience.failures == 1, server.hasAnswered(url) {
                    log.warn("\(url.lastPathComponent): \(ErrorWords.of(error)) — repeating the request")
                }
                try await pause(patience.pause)
            }
        }
    }
}
