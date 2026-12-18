import Foundation

/// What the server said about a cached extract, kept beside it. A HEAD request shows whether the
/// source changed, so an unchanged extract is not hashed. It also tests an extract without `.md5`.
struct CacheStamp: Codable, Equatable {
    static let olderBy: TimeInterval = 12 * 3600

    /// As reported at the last fetch.
    var size: Int64
    /// Verbatim, compared as a string.
    var lastModified: String?
    /// Where published.
    var md5: String?

    static func url(for file: URL) -> URL {
        file.appendingPathExtension("stamp")
    }

    static func read(besides file: URL) -> CacheStamp? {
        read(at: url(for: file))
    }

    static func read(at stamp: URL) -> CacheStamp? {
        guard let data = try? Data(contentsOf: stamp) else { return nil }
        return try? JSONDecoder().decode(CacheStamp.self, from: data)
    }

    static func remove(besides file: URL) {
        FileTools.removeIfPresent(url(for: file))
    }

    func write(besides file: URL) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        try? FileTools.write(data, to: Self.url(for: file))
    }

    /// Settles staleness without reading the file. False without a checksum.
    func isSuperseded(by remoteMD5: String) -> Bool {
        guard let md5 else { return false }
        return md5 != remoteMD5
    }

    /// Whether the offer is older than the cached copy: a mirror without `-latest` offers an older
    /// dated file. Only by more than `olderBy`, as the clock of a proxy may be hours off.
    func isNewer(thanOffered remoteModified: String?) -> Bool {
        guard let lastModified, let remoteModified,
            let cached = HTTPDate.date(of: lastModified),
            let offered = HTTPDate.date(of: remoteModified)
        else { return false }
        return cached.timeIntervalSince(offered) > Self.olderBy
    }

    /// Whether the server offers what was cached. False where it reports neither size nor date.
    func matches(size remoteSize: Int64, lastModified remoteModified: String?) -> Bool {
        guard remoteSize > 0, remoteSize == size else { return false }
        guard let remoteModified, let lastModified else { return false }
        return remoteModified == lastModified
    }
}
