/// A probe launches a program, and a screen needs the answer on every frame.
final class ProbeCache<Value: Sendable>: Sendable {
    private let state = Locked<(answer: Value?, round: Int)>((nil, 0))

    /// `find` runs outside the lock, so 2 first callers may both run it.
    func value(_ find: () -> Value) -> Value {
        let (held, round) = state.withLock { $0 }
        if let held { return held }
        let found = find()
        state.withLock { state in
            // Found before a `forget()`, it may be out of date.
            if state.round == round { state.answer = found }
        }
        return found
    }

    func forget() {
        state.withLock { $0 = (nil, $0.round + 1) }
    }
}
