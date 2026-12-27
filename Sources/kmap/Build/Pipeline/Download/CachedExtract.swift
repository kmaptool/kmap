import Foundation

struct CachedExtract: Sendable {
    let url: URL

    var exists: Bool { FileTools.exists(url) }
    var size: Int64 { FileTools.size(of: url) }
    var stamp: CacheStamp? { CacheStamp.read(besides: url) }

    var identity: ExtractIdentity {
        ExtractIdentity(
            size: size,
            modified: FileTools.modified(of: url),
            stamp: try? Data(contentsOf: CacheStamp.url(for: url))
        )
    }

    /// As a finished download left it. One put back as suspect has no date.
    var isDated: Bool { stamp.map { $0.size == size && $0.lastModified != nil } ?? false }

    func isCurrent(_ remote: RemoteInfo?) -> Bool {
        guard let remote, let stamp else { return false }
        return size == stamp.size && stamp.matches(size: remote.size, lastModified: remote.lastModified)
    }

    /// The 2 dates where the whole copy is newer than the server's.
    func newer(than remote: RemoteInfo?) -> (cached: String, offered: String)? {
        guard let stamp, size == stamp.size, stamp.isNewer(thanOffered: remote?.lastModified),
            let cached = stamp.lastModified, let offered = remote?.lastModified
        else { return nil }
        return (cached, offered)
    }
}
