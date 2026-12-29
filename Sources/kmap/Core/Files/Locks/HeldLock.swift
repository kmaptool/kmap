import Foundation

/// A lock between processes, held for the life of this value. For work that must not run 2 times at
/// once.
///
/// `@unchecked Sendable`: nothing changes after `init`.
final class HeldLock: @unchecked Sendable {
    private static let attempts = 8

    private let file: LockFile?
    /// Whether the lock file did not open for lack of rights, as the file of another user.
    let refused: Bool

    /// Without waiting. Nil where another process holds the lock.
    /// - Parameter shared: together with other shared holders.
    init?(trying url: URL, shared: Bool = false) {
        for attempt in 1... {
            let opened: LockFile
            do { opened = try LockFile(url) } catch {
                file = nil
                refused = (error as? LockFileClosed)?.isRefused == true
                return
            }
            let result = opened.tryLock(shared: shared)
            if result != .failed, attempt < Self.attempts, opened.isRemoved {
                opened.close()
                continue
            }
            if result == .locked {
                // A sweep of old locks goes by this time.
                opened.touch()
                file = opened
                refused = false
                return
            }
            opened.close()
            if result == .busy { return nil }
            break
        }
        file = nil
        refused = false
    }

    deinit { file?.close() }

    /// False where the file cannot be locked and the work goes on without. To be checked before a
    /// removal.
    var isHeld: Bool { file != nil }

    /// Whether it is held alone, also by this process: a shared lock does not count. Does not change
    /// the time of the file.
    static func isTaken(_ url: URL) -> Bool {
        guard let file = try? LockFile(url) else { return false }
        defer { file.close() }
        return file.tryLock(shared: true) == .busy
    }

    /// Tried for a moment, as another kmap may only be checking the lock.
    static func soon(_ url: URL) -> HeldLock? {
        for _ in 1..<attempts {
            if let lock = HeldLock(trying: url) { return lock }
            Thread.sleep(forTimeInterval: 0.02)
        }
        return HeldLock(trying: url)
    }

    /// Nil once the task is cancelled.
    static func waiting(for url: URL, shared: Bool = false) async -> HeldLock? {
        while !Task.isCancelled {
            if let lock = HeldLock(trying: url, shared: shared) { return lock }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        return nil
    }
}
