import Foundation

/// A value that arrives once. A 2nd `open` is ignored.
final class Gate<Value: Sendable>: Sendable {
    private struct State {
        var value: Value?
        var waiting: [@Sendable (Value) -> Void] = []
    }

    private let state = Locked(State())

    /// The value if it has arrived, without waiting for it.
    var opened: Value? { state.withLock { $0.value } }

    func open(_ value: Value) {
        let waiting = state.withLock { state -> [@Sendable (Value) -> Void] in
            guard state.value == nil else { return [] }
            state.value = value
            defer { state.waiting = [] }
            return state.waiting
        }
        for waiter in waiting { waiter(value) }
    }

    /// Runs `body` with the value, at once where it has arrived.
    func whenOpen(_ body: @escaping @Sendable (Value) -> Void) {
        let now = state.withLock { state -> Value? in
            if let value = state.value { return value }
            state.waiting.append(body)
            return nil
        }
        if let now { body(now) }
    }

    /// Blocks the thread until the value arrives. Not for one of the cooperative pool.
    func wait() -> Value {
        let arrived = DispatchSemaphore(value: 0), landed = Locked<Value?>(nil)
        whenOpen { value in
            landed.withLock { $0 = value }
            arrived.signal()
        }
        arrived.wait()
        guard let value = landed.withLock({ $0 }) else { preconditionFailure("signalled without a value") }
        return value
    }
}
