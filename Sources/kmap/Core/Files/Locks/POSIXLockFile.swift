#if !os(Windows)
import Foundation

/// An open lock file, locked by `flock`.
struct LockFile {
    private let url: URL
    private let descriptor: Int32

    /// - Throws: `LockFileClosed`.
    init(_ url: URL) throws {
        // Not inherited, or a tool that kmap starts would keep the lock.
        var descriptor = open(url.nativePath, O_CREAT | O_RDWR | O_CLOEXEC, 0o644)
        // The file of another user opens only for reading, which is enough for a lock.
        if descriptor < 0, errno == EACCES { descriptor = open(url.nativePath, O_RDONLY | O_CLOEXEC) }
        guard descriptor >= 0 else { throw LockFileClosed(isRefused: errno == EACCES || errno == EPERM) }
        self.url = url
        self.descriptor = descriptor
    }

    /// The same for every path of the file.
    var identity: String? {
        var held = stat()
        return fstat(descriptor, &held) == 0 ? "\(held.st_dev)-\(held.st_ino)" : nil
    }

    /// Another process may have removed the file before the lock, which then keeps nobody out.
    var isRemoved: Bool {
        var held = stat(), named = stat()
        guard fstat(descriptor, &held) == 0 else { return false }
        if stat(url.nativePath, &named) != 0 { return errno == ENOENT }
        return held.st_dev != named.st_dev || held.st_ino != named.st_ino
    }

    func tryLock(shared: Bool) -> LockAttempt {
        guard flock(descriptor, (shared ? LOCK_SH : LOCK_EX) | LOCK_NB) != 0 else { return .locked }
        return errno == EWOULDBLOCK ? .busy : .failed
    }

    func waitForLock() {
        // A signal ends the call.
        while flock(descriptor, LOCK_EX) != 0, errno == EINTR {}
    }

    func touch() { futimens(descriptor, nil) }

    func close() {
        flock(descriptor, LOCK_UN)
        Foundation.close(descriptor)
    }
}
#endif
