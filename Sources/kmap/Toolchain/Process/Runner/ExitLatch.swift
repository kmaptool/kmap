import Foundation

/// An exit may arrive before anything waits for it.
final class ExitLatch: Sendable {
    private let state = Locked<(exited: Bool, waiter: CheckedContinuation<Void, Never>?)>((false, nil))

    func signal() {
        let waiting = state.withLock { state in
            state.exited = true
            defer { state.waiter = nil }
            return state.waiter
        }
        waiting?.resume()
    }

    func wait(_ continuation: CheckedContinuation<Void, Never>) {
        let exited = state.withLock { state in
            if !state.exited { state.waiter = continuation }
            return state.exited
        }
        if exited { continuation.resume() }
    }
}
