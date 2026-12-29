import Foundation

/// The lock of a download between kmap processes.
enum DownloadLock {
    static let prefix = "download-"

    /// The lock file for the download of `destination`. The name includes the folder, as 2 sources
    /// have tiles of the same names.
    static func file(for destination: URL) -> URL {
        // The same for a folder and for a link to it.
        let folder = FileTools.resolvingLinks(destination.deletingLastPathComponent()).lastPathComponent
        return Paths.locks.appendingPathComponent(
            "\(prefix)\(Slug.of(folder))-\(Slug.of(destination.lastPathComponent)).lock"
        )
    }

    /// Waits while another kmap holds the lock, as both would write into the same part files.
    /// - Parameter isCancelled: checked while waiting.
    static func hold(
        for destination: URL,
        log: Log,
        isCancelled: () -> Bool
    ) async throws -> HeldLock {
        Folders.ensure(Paths.locks)
        let lockFile = file(for: destination)
        var told = false
        while true {
            if let lock = HeldLock(trying: lockFile) { return lock }
            if !told {
                log.step(
                    "\(destination.lastPathComponent) is being downloaded by another kmap process — on hold until it ends"
                )
                told = true
            }
            if isCancelled() { throw DownloadError.cancelled }
            try await Task.sleep(nanoseconds: 500_000_000)
        }
    }
}
