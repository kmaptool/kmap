import Foundation

struct ExtractJob {
    let region: Region
    /// The mirror's `-latest` file, or a dated one standing in.
    var source: URL
    let destination: URL
    /// "2/3" and a separator. Empty for 1 region.
    let label: String
    let part: @Sendable (Double) -> Double
    let bytesAfter: Double
    var expected: Task<String?, Never>?
    var checksumURL: URL?
    var remote: RemoteInfo?
    var unreachable: String?
    /// The copy found at the start: the only one a failed fetch falls back on.
    var fallback: ExtractIdentity?
    var verified = false

    var cached: CachedExtract { CachedExtract(url: destination) }

    mutating func adopt(_ probe: ExtractProbe, server: ServerRecord, log: Log) {
        unreachable = probe.refused
        guard let found = probe.source else {
            if expected == nil, let md5 = region.md5URL {
                checksumURL = md5
                // One that is silent has no checksum either.
                if !server.isGivenUp(md5) { expected = Task { await PublishedMD5.fetch(md5) } }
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
        expected = found.md5.map { url in Task { await PublishedMD5.fetch(url) } }
    }

    /// The published checksum. A stop ends the wait for it.
    func published() async throws -> String? {
        guard let expected else { return nil }
        let sum = await withTaskCancellationHandler {
            await expected.value
        } onCancel: {
            expected.cancel()
        }
        try Task.checkCancellation()
        return sum
    }

    /// - Parameter date: of the copy, where the server gave none.
    func stamp(md5: String?, dated date: String? = nil) {
        CacheStamp(size: cached.size, lastModified: remote?.lastModified ?? date, md5: md5).write(besides: destination)
    }
}
