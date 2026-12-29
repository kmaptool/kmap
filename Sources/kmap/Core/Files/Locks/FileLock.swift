import Foundation

/// A lock between processes for short work. Reentrant within a thread.
enum FileLock {
    /// Where the file cannot be opened, `body` runs unlocked.
    static func holding<T>(_ file: URL, _ body: () throws -> T) rethrows -> T {
        guard let lock = try? LockFile(file) else { return try body() }
        defer { lock.close() }
        // By the file and not by its path, which has several spellings.
        let own = Thread.current.threadDictionary, key = lock.identity.map { "kmap.lock." + $0 }
        if let key {
            guard own[key] == nil else { return try body() }
            own[key] = true
        }
        defer { if let key { own.removeObject(forKey: key) } }
        lock.waitForLock()
        return try body()
    }
}
