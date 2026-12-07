import Foundation

struct ExtractJob {
    let region: Region
    /// The mirror's `-latest` file, or a dated one standing in.
    var source: URL
    let destination: URL
    /// "2/3" and a separator. Empty for 1 region.
    let label: String
    let part: @Sendable (Double) -> Double
    let bytesAfter: Int64
    var expected: Task<String?, Never>?
    var checksumURL: URL?
    var remote: Downloader.RemoteInfo?
    var unreachable: String?
    /// The copy found at the start: the only one a failed fetch falls back on.
    var fallback: ExtractIdentity?
    var verified = false

    var cached: CachedExtract { CachedExtract(url: destination) }

    /// Beside the cache. Every kmap fetching it holds its lock.
    static func landing(of destination: URL) -> URL { destination.appendingPathExtension("new") }

    mutating func adopt(_ probe: ExtractProbe, log: Log) {
        unreachable = probe.refused
        guard let found = probe.source else {
            if expected == nil, let md5 = region.md5URL {
                checksumURL = md5
                expected = Task { await Downloader.fetchExpectedMD5(md5) }
            }
            return
        }
        remote = found.info
        if let standIn = found.standIn, found.url != source {
            log.warn(
                "the mirror is not serving \(source.lastPathComponent) — taking \(standIn), the newest that answers"
            )
        }
        source = found.url
        checksumURL = found.md5
        expected = found.md5.map { url in Task { await Downloader.fetchExpectedMD5(url) } }
    }

    func stamp(md5: String?) {
        CacheStamp(size: cached.size, lastModified: remote?.lastModified, md5: md5).write(besides: destination)
    }
}
