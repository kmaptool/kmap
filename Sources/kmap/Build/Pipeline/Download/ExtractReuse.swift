import Foundation

/// A cached extract serves while the server still publishes exactly it. The stamp settles the
/// common case, the checksum the rest.
struct ExtractReuse: BuildStep {
    let context: BuildContext
    let progress: ExtractProgress

    /// False where a download is needed. The older copy stays until it lands.
    func isServed(_ job: inout ExtractJob) async throws -> Bool {
        board.set(.download, .running, t("starting"))
        guard job.cached.exists else { return false }
        job.fallback = job.cached.identity
        board.set(.download, .running, t("checking for a newer extract"))
        let served = try await serves(&job)
        if served { progress.settleOnCache(job) }
        return served
    }

    private func serves(_ job: inout ExtractJob) async throws -> Bool {
        if job.cached.isCurrent(job.remote) {
            log.ok("cached extract is current (\(Fmt.bytes(job.cached.size)))")
            return true
        }
        if let dates = job.cached.newer(than: job.remote) {
            log.ok(
                "the server offers an extract published \(dates.offered), older than the cached one"
                    + " (\(dates.cached)) — keeping the cached extract"
            )
            return true
        }
        guard let published = try await job.published() else { return servesUnchecked(job) }
        if job.cached.stamp?.isSuperseded(by: published) == true {
            log.append("the server publishes a newer extract — fetching it")
            return false
        }
        return try matches(published, &job)
    }

    /// With no checksum, only a server out of reach keeps the cached copy: a download would fail
    /// too.
    private func servesUnchecked(_ job: ExtractJob) -> Bool {
        guard let remote = job.remote else {
            log.warn(
                "could not reach the server (\(job.unreachable ?? "no answer"))"
                    + " — building from the cached extract (\(Fmt.bytes(job.cached.size))), which may be out of date"
            )
            return true
        }
        if let cached = job.cached.stamp?.lastModified, let offered = remote.lastModified {
            log.append(
                "the server offers an extract published \(offered), the cached one is from"
                    + " \(cached), and no checksum could be had — downloading it"
            )
        } else {
            log.append(
                "no checksum to be had and the server is offering something"
                    + " different — downloading a fresh copy"
            )
        }
        return false
    }

    private func matches(_ published: String, _ job: inout ExtractJob) throws -> Bool {
        log.step("found a cached extract — verifying it")
        job.verified = true
        let (hashed, recorded) = (job.cached.identity, job.cached.stamp)
        let found = try progress.checksum(of: job.destination, saying: t("verifying cached copy"))
        if found == published {
            log.ok("cached extract is current (\(Fmt.bytes(job.cached.size)))")
            // Without an answer of the server the date of the same copy holds.
            job.stamp(md5: found, dated: recorded?.md5 == found ? recorded?.lastModified : nil)
            return true
        }
        // Stale, or damaged where the stamp has the published sum. Only the hashed copy: another
        // kmap may have put a fresh one in its place.
        let cached = job.cached
        let damaged = SuspectExtract.holding(cached.url) {
            guard let recorded, recorded.md5 == published, cached.identity == hashed else { return false }
            SuspectExtract.undate(cached.url, recorded)
            return true
        }
        if damaged { job.fallback = nil }
        log.append("the cached extract is not what the server publishes — fetching it again")
        return false
    }
}
