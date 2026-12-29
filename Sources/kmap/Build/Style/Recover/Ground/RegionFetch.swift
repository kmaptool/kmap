import Foundation

struct RegionFetch {
    let downloader: Downloader
    let connections: Int

    static func size(of region: Region) async -> Int64? {
        guard let url = region.pbfURL else { return nil }
        return try? await RemoteProbe.info(of: url).size
    }

    /// Checked and stamped as a build does.
    /// - Returns: false where the wait for the cache was cancelled.
    func fetch(_ regions: [Region], starting: (Region) async -> Void = { _ in }) async throws -> Bool {
        guard let inUse = await CacheUseLock.holdingOff(elevation: false) else { return false }
        defer { withExtendedLifetime(inUse) {} }
        for region in regions {
            guard let latest = region.pbfURL else { continue }
            await starting(region)
            let destination = CachedExtracts.destination(for: region)
            let lock = try await downloader.holdingDownload(of: ExtractLanding.file(for: destination))
            defer { withExtendedLifetime(lock) {} }
            if CachedExtracts.holds(region) { continue }
            // The `-latest` alias may be broken.
            let found = try? await ExtractLocator.locate(latest, noting: downloader.server)
            let checksumURL = found.map { $0.md5 } ?? region.md5URL
            let landing = ExtractLanding(
                source: found?.url ?? latest,
                destination: destination,
                checksumURL: checksumURL
            ) { try FileMD5.of($0, shouldStop: { Task.isCancelled }) }
            var remote = found?.info, sum: String?
            if let checksumURL { sum = await PublishedMD5.fetch(checksumURL) }
            if try !landing.isWhole(sum) {
                remote = try await downloader.download(
                    url: landing.source,
                    to: landing.file,
                    connections: connections,
                    lockHeld: true
                )
                sum = try await landing.check(sum)
            }
            try landing.settle()
            CacheStamp(size: FileTools.size(of: destination), lastModified: remote?.lastModified, md5: sum)
                .write(besides: destination)
        }
        return true
    }
}
