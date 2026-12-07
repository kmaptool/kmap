import Foundation

/// Damage that keeps an extract's size shows only when it will not decode. The extracts are then
/// checked, and the damaged fetched again, once.
struct ExtractRepair: BuildStep {
    let context: BuildContext

    static func isDamage(_ error: Error) -> Bool {
        error is PBFError || error is Deflate.Failure
    }

    /// The running stages go back to pending, or they keep spinning beside the download.
    /// - Returns: nil where none was damaged and the failure is another's.
    func refetch(among extracts: [URL]) async throws -> [URL]? {
        let (closingStatus, closingLine) = (board.status(of: .download), board.detail(of: .download))
        board.set(.download, .running, t("verifying cached copy"))
        let damaged = damaged(among: extracts)
        guard !damaged.isEmpty else {
            board.set(.download, closingStatus, closingLine)
            return nil
        }
        // Not deleted: it may be whole, and the mirror out of reach.
        var aside: [(kept: URL, extract: URL)] = []
        for extract in damaged {
            log.warn(
                "the downloaded map data in \(extract.lastPathComponent) was damaged on"
                    + " disk — downloading it again"
            )
            if let kept = SuspectExtract.putAside(extract) { aside.append((kept, extract)) }
        }
        for id in board.running where id != .download { board.set(id, .pending, "") }
        board.set(.download, .running, t("cached copy was damaged — downloading again"))
        do {
            let fetched = try await DownloadStage(context: context).run()
            for held in aside {
                FileTools.removeIfPresent(held.kept)
                FileTools.removeIfPresent(SuspectExtract.keptStamp(besides: held.extract))
            }
            return fetched
        } catch {
            // Back where the fetch failed, gone where a fresh copy came.
            for held in aside { SuspectExtract.settle(besides: held.extract) }
            throw error
        }
    }

    /// One without a recorded checksum counts as damaged: only a new fetch can tell.
    func damaged(among extracts: [URL]) -> [URL] {
        let progress = ExtractProgress(context: context)
        return extracts.filter { extract in
            guard let recorded = CacheStamp.read(besides: extract)?.md5 else { return true }
            let found = try? progress.checksum(of: extract, saying: t("verifying cached copy"))
            // A hash cut short says nothing.
            if control.isCancelled { return false }
            return found != recorded
        }
    }
}
