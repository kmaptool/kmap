/// The cancellation of a task for the threads of `concurrentPerform`, which have no
/// `Task.isCancelled`. Raised by the cancellation handler of the task.
final class StopFlag: Sendable {
    private let raised = Locked(false)

    var isRaised: Bool { raised.withLock { $0 } }

    func raise() { raised.withLock { $0 = true } }
}
