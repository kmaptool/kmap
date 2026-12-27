import Foundation

struct DataPackFetch {
    let pack: DataPack
    let downloader: Downloader
    var connections = Downloader.connections

    /// A pack on another disk stays there. A link to nothing leads to itself, and is replaced.
    private var destination: URL {
        FileTools.type(of: pack.file) == .typeSymbolicLink ? pack.target : pack.file
    }

    private var stamp: (Data?, Date?) {
        let file = CacheStamp.url(for: pack.file)
        return (try? Data(contentsOf: file), FileTools.modified(of: file))
    }

    static func staging(for destination: URL) -> URL { destination.appendingPathExtension("new") }

    /// - Parameter lastModified: of the update wanted; nil for an install.
    func run(lastModified: String? = nil) async throws {
        let destination = destination
        let staging = Self.staging(for: destination)
        let before = stamp
        // Another kmap with the same pack waits, and then finds it in place.
        let lock = try await downloader.holdingDownload(of: staging)
        defer { withExtendedLifetime(lock) {} }
        if let lastModified {
            if CacheStamp.read(besides: pack.file)?.lastModified == lastModified { return }
        } else {
            let after = stamp
            if FileTools.exists(pack.file), after.0 != nil, after != before { return }
        }
        let fetched = try await downloader.download(
            url: pack.url,
            to: staging,
            connections: connections,
            lockHeld: true
        )
        guard DataPack.isPack(staging) else {
            FileTools.removeIfPresent(staging)
            throw DownloadError.wrongKind(pack.url.lastPathComponent)
        }
        try Paths.make(destination.deletingLastPathComponent())
        // Without one the pack goes by its own date; by an old one it would be out of date.
        CacheStamp.remove(besides: pack.file)
        try ToolSwap.alone { try FileTools.replace(destination, with: staging) }
        CacheStamp(size: fetched.size, lastModified: fetched.lastModified, md5: nil).write(besides: pack.file)
    }
}
