import Foundation

struct ExtractFetch: BuildStep {
    let context: BuildContext
    let progress: ExtractProgress

    /// - Returns: false where another kmap fetched it first.
    func run(_ job: inout ExtractJob) async throws -> Bool {
        log.step("downloading \(job.source.lastPathComponent)")
        let downloader = control.makeDownloader(log)
        let monitor = watch(downloader, for: job)
        defer { monitor.cancel() }

        // Beside the cached copy, which only a whole, checked file replaces.
        let landing = ExtractJob.landing(of: job.destination)
        // Held to the move into the cache, or another kmap writes over the file being checked.
        let lock = try await downloader.holdingDownload(of: landing)
        defer { withExtendedLifetime(lock) {} }
        if job.cached.isCurrent(job.remote) {
            log.ok("another kmap has just downloaded it")
            progress.settleOnCache(job)
            return false
        }
        let sum: String?
        if let whole = try await wholeSum(of: landing, job) {
            log.append("the file a stopped run downloaded is whole — not fetched again")
            sum = whole
        } else {
            try await downloader.download(
                url: job.source,
                to: landing,
                connections: recipe.downloadConnections,
                lockHeld: true
            )
            sum = try await checkedSum(of: landing, &job)
        }
        // A copy put back by another kmap would stand in the way.
        try SuspectExtract.holding(job.destination) {
            FileTools.removeIfPresent(job.destination)
            CacheStamp.remove(besides: job.destination)
            try FileTools.move(landing, to: job.destination)
        }
        if sum == nil {
            log.warn("no .md5 to be had for this extract — skipping checksum verification")
            // Stamped anyway, or the next build fetches it all again.
            if job.remote == nil { job.adopt(await ExtractProbe.ask(job.source), log: log) }
        } else {
            log.ok("checksum verified")
        }
        job.stamp(md5: sum)
        log.ok("downloaded \(Fmt.bytes(job.cached.size))")
        return true
    }

    private func watch(_ downloader: Downloader, for job: ExtractJob) -> Task<Void, Never> {
        let (label, part, bytesAfter, board) = (job.label, job.part, job.bytesAfter, board)
        return Task {
            while !Task.isCancelled {
                let progress = downloader.progress
                let left = DownloadSlices.secondsLeft(
                    ofFile: progress.eta,
                    rate: progress.rate,
                    bytesAfter: bytesAfter
                )
                board.detail(.download, label + progress.line(secondsLeft: left), fraction: part(progress.fraction))
                try? await Task.sleep(nanoseconds: StageBoard.progressTick)
            }
        }
    }

    /// A run stopped while checking leaves a whole download with no parts beside it.
    private func wholeSum(of landing: URL, _ job: ExtractJob) async throws -> String? {
        guard FileTools.exists(landing), !PartFiles(destination: landing).hasParts,
            let expected = await job.expected?.value
        else { return nil }
        return try progress.checksum(of: landing, saying: job.label + t("verifying checksum")) == expected
            ? expected : nil
    }

    private func checkedSum(of landing: URL, _ job: inout ExtractJob) async throws -> String? {
        var published = await job.expected?.value
        // A mirror that hung before the download may answer after it.
        if published == nil, let url = job.checksumURL { published = await Downloader.fetchExpectedMD5(url) }
        guard let expected = published else { return nil }
        let found = try progress.checksum(of: landing, saying: job.label + t("verifying checksum"))
        if found == expected { return found }
        // Published during the download, this is the new file's, and the stamp takes its date.
        if let url = job.checksumURL, await Downloader.fetchExpectedMD5(url) == found {
            if let info = try? await Downloader.probe(job.source) { job.remote = info }
            return found
        }
        FileTools.removeIfPresent(landing)
        throw DownloadError.checksumMismatch(expected: expected, got: found)
    }
}
