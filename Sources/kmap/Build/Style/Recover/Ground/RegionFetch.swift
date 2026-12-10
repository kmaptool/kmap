import Foundation

struct RegionFetch {
    let downloader: Downloader
    let connections: Int

    static func size(of region: Region) async -> Int64? {
        guard let url = region.pbfURL else { return nil }
        return try? await Downloader.probe(url).size
    }

    /// Checked and stamped as a build does.
    /// - Returns: false where the wait for the cache was cancelled.
    func fetch(_ regions: [Region], starting: (Region) async -> Void = { _ in }) async throws -> Bool {
        // Keeps a cache clear from starting meanwhile.
        Paths.ensure(Paths.locks)
        guard let inUse = await HeldLock.waiting(for: CacheClearing.inUseLock(elevation: false), shared: true)
        else { return false }
        defer { withExtendedLifetime(inUse) {} }
        for region in regions {
            guard let latest = region.pbfURL else { continue }
            await starting(region)
            let destination = CachedExtracts.destination(for: region)
            let landing = ExtractJob.landing(of: destination)
            let lock = try await downloader.holdingDownload(of: landing)
            defer { withExtendedLifetime(lock) {} }
            if FileTools.exists(destination) { continue }
            // The `-latest` alias may be broken.
            let found = try? await ExtractLocator.locate(latest)
            let sum = found.map { $0.md5 } ?? region.md5URL
            var expected: String?
            if let sum { expected = await Downloader.fetchExpectedMD5(sum) }
            // Left by a run stopped while checking it.
            var whole = false
            if FileTools.exists(landing), !PartFiles(destination: landing).hasParts, let expected {
                whole = try Downloader.md5(of: landing, shouldStop: { Task.isCancelled }) == expected
            }
            if !whole {
                try await downloader.download(
                    url: found?.url ?? latest,
                    to: landing,
                    connections: connections,
                    lockHeld: true
                )
            }
            var md5: String?
            if let expected {
                let got = whole ? expected : try Downloader.md5(of: landing, shouldStop: { Task.isCancelled })
                guard got == expected else {
                    FileTools.removeIfPresent(landing)
                    throw DownloadError.checksumMismatch(expected: expected, got: got)
                }
                md5 = got
            }
            // A copy put back by a build gives way.
            try SuspectExtract.holding(destination) {
                FileTools.removeIfPresent(destination)
                CacheStamp.remove(besides: destination)
                try FileTools.move(landing, to: destination)
                CacheStamp(
                    size: FileTools.size(of: destination),
                    lastModified: found?.info.lastModified,
                    md5: md5
                ).write(besides: destination)
            }
        }
        return true
    }
}
