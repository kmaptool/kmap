import Foundation

/// 1 writer to a folder of tiles at a time, of all kmaps, as adjacent tiles share heights.
enum HGTFolderLock {
    private static let prefix = "landing-"
    /// The threads of this process wait here, also where the file cannot be locked.
    private static let threads = NSLock()

    static func holding<Result>(_ directory: URL, _ body: () throws -> Result) rethrows -> Result {
        threads.lock()
        defer { threads.unlock() }
        Folders.ensure(Paths.locks)
        return try FileLock.holding(FolderLock.url(prefix, for: directory), body)
    }
}
