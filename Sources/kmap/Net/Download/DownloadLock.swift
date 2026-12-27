import Foundation

/// The lock of a download, over all the kmap processes.
enum DownloadLock {
    static let prefix = "download-"

    /// The file the lock on `destination`'s download is held on. Named with its folder
    /// too: 2 sources keep tiles of 1 name, each in its own.
    static func file(for destination: URL) -> URL {
        // The same for a folder and for a link to it.
        let folder = FileTools.resolvingLinks(destination.deletingLastPathComponent()).lastPathComponent
        return Paths.locks.appendingPathComponent(
            "\(prefix)\(FileTools.slugify(folder))-\(FileTools.slugify(destination.lastPathComponent)).lock"
        )
    }

    /// The lock on `destination`'s download, waited for while another kmap holds it: both
    /// would write into the same part files.
    /// - Parameter isCancelled: checked while waiting.
    static func hold(
        for destination: URL,
        log: Log,
        isCancelled: () -> Bool
    ) async throws -> HeldLock {
        Paths.ensure(Paths.locks)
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
