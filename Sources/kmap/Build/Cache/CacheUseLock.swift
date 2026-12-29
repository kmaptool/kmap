import Foundation

/// Whether a cache is in use.
enum CacheUseLock {
    /// Shared by the builds and exclusive to a clear, so that neither starts during the other.
    static func file(elevation: Bool) -> URL {
        Paths.locks.appendingPathComponent(elevation ? "elevation-in-use.lock" : "extracts-in-use.lock")
    }

    /// Held while a cache is read or filled, so that no clear starts.
    /// - Returns: nil where the wait for a clear was cancelled.
    static func holdingOff(elevation: Bool) async -> HeldLock? {
        Folders.ensure(Paths.locks)
        return await HeldLock.waiting(for: file(elevation: elevation), shared: true)
    }
}
