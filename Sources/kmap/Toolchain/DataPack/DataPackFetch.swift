import Foundation

struct DataPackFetch {
    let pack: DataPack
    let downloader: Downloader
    var connections = Downloader.connections

    /// A pack on another disk stays there. A link to nothing is replaced.
    private var destination: URL {
        let isLink = FileTools.type(of: pack.file) == .typeSymbolicLink
        return isLink && FileTools.exists(pack.target) ? pack.target : pack.file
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
        try await downloader.download(url: pack.url, to: staging, connections: connections, lockHeld: true)
        var stamped = lastModified
        if stamped == nil { stamped = (try? await Downloader.probe(pack.url))?.lastModified }
        Paths.ensure(destination.deletingLastPathComponent())
        try ToolSwap.alone { try FileTools.replace(destination, with: staging) }
        CacheStamp(size: FileTools.size(of: destination), lastModified: stamped, md5: nil).write(besides: pack.file)
    }
}
