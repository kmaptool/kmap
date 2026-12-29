import Foundation

/// A value behind a lock, for threads that no actor can serve, as a callback that writes and a task
/// that reads.
///
/// `@unchecked Sendable`: the value is reached only in `withLock`.
final class Locked<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value

    init(_ value: Value) {
        self.value = value
    }

    /// Not `async`: an `NSLock` must not be held across a suspension.
    func withLock<T>(_ body: (inout Value) throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body(&value)
    }
}
