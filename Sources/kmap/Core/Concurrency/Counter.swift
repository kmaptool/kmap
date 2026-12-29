/// A count that tasks on any thread add to.
final class Counter: Sendable {
    private let count = Locked(0)

    var value: Int { count.withLock { $0 } }

    func increment() { count.withLock { $0 += 1 } }

    /// Counts 1 more and returns the count.
    func incremented() -> Int {
        count.withLock {
            $0 += 1
            return $0
        }
    }

    /// Returns the count and counts 1 more: the number of the next item, from 0.
    func takeNext() -> Int { incremented() - 1 }
}
