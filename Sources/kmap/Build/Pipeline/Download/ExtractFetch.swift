import Foundation

struct ExtractFetch: BuildStep {
    let context: BuildContext
    let progress: ExtractProgress

    /// - Returns: false where another kmap fetched it first.
    func run(_ job: inout ExtractJob) async throws -> Bool {
        log.step("downloading \(job.source.lastPathComponent)")
        let downloader = control.makeDownloader(log)
        let (progress, saying) = (progress, job.label + t("verifying checksum"))
        let landing = ExtractLanding(source: job.source, destination: job.destination, checksumURL: job.checksumURL) {
            try progress.checksum(of: $0, saying: saying)
        }
        // Held to the move into the cache, or another kmap writes over the file being checked.
        let before = job.cached.identity
        let lock = try await downloader.holdingDownload(of: landing.file)
        defer { withExtendedLifetime(lock) {} }
        // Without an answer of the mirror, a copy that came during the wait is the newest.
        let came = job.remote == nil && job.cached.isDated && job.cached.identity != before
        if came || job.cached.isCurrent(job.remote) || job.cached.newer(than: job.remote) != nil {
            log.ok("just downloaded by another kmap process")
            progress.settleOnCache(job)
            return false
        }
        var sum = try await job.published()
        if try landing.isWhole(sum) {
            log.append("the file a stopped run downloaded is whole — not fetched again")
        } else {
            job.remote = try await download(job, to: landing.file, with: downloader)
            sum = try await landing.check(sum)
        }
        try landing.settle()
        if sum == nil {
            log.warn("no .md5 to be had for this extract — skipping checksum verification")
        } else {
            log.ok("checksum verified")
        }
        job.stamp(md5: sum)
        log.ok("downloaded \(Fmt.bytes(job.cached.size))")
        return true
    }

    private func download(
        _ job: ExtractJob,
        to file: URL,
        with downloader: Downloader
    ) async throws -> RemoteInfo {
        let monitor = watch(downloader, for: job)
        defer { monitor.cancel() }
        return try await downloader.download(
            url: job.source,
            to: file,
            connections: recipe.downloadConnections,
            lockHeld: true
        )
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
                // The size is not known at first.
                if progress.total > 0 {
                    board.detail(
                        .download,
                        label + DownloadLine.text(progress, secondsLeft: left),
                        fraction: part(progress.fraction)
                    )
                }
                try? await Task.sleep(nanoseconds: StageBoard.progressTick)
            }
        }
    }
}
