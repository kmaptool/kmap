import Foundation

enum DataPackMirror {
    /// Nil also where the server gives neither a date nor another size: 2 GB are not
    /// downloaded on a guess.
    static func news(
        of pack: DataPack,
        probe: (URL) async throws -> Downloader.RemoteInfo = { try await Downloader.probeRetrying($0) }
    ) async throws -> DataPackNews? {
        guard pack.isInstalled else { return nil }
        let remote = try await probe(pack.url)
        let published = remote.lastModified.flatMap(HTTPDate.date(of:))
        if let stamp = CacheStamp.read(besides: pack.file), stamp.lastModified != nil, remote.lastModified != nil {
            if stamp.matches(size: remote.size, lastModified: remote.lastModified) { return nil }
        } else if let published, let downloaded = FileTools.modified(of: pack.target) {
            if published <= downloaded { return nil }
        } else if remote.size == FileTools.size(of: pack.target) {
            return nil
        }
        return DataPackNews(size: remote.size, lastModified: remote.lastModified, published: published)
    }
}
