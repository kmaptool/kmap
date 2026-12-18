import Foundation

/// 1 rebuild and the number of its callers.
final class PatchRebuild: Sendable {
    typealias Outcome = (renewed: Bool, failure: String?)

    let id: UUID
    let task: Task<Outcome, Never>

    private let waiting = Locked(1)

    init(id: UUID, task: Task<Outcome, Never>) {
        self.id = id
        self.task = task
    }

    /// False once the last one has left.
    func join() -> Bool {
        waiting.withLock { count in
            guard count > 0 else { return false }
            count += 1
            return true
        }
    }

    /// Returns whether this was the last one.
    func leave() -> Bool {
        waiting.withLock { count in
            count -= 1
            return count == 0
        }
    }
}
