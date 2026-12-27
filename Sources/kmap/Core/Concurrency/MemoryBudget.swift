/// Memory that tasks take in turn, so that all of them together stay within it.
final class MemoryBudget: Sendable {
    private struct State {
        var free: Int
        var waiting: [(bytes: Int, turn: CheckedContinuation<Void, Never>)] = []
    }

    private let whole: Int
    private let state: Locked<State>

    init(bytes: Int) {
        whole = max(0, bytes)
        state = Locked(State(free: whole))
    }

    /// Waits until the bytes are free. A request for more than there is runs alone.
    func holding<T>(_ bytes: Int, _ body: () throws -> T) async rethrows -> T {
        let bytes = min(max(0, bytes), whole)
        await take(bytes)
        defer { give(bytes) }
        return try body()
    }

    private func take(_ bytes: Int) async {
        await withCheckedContinuation { turn in
            let isFree = state.withLock { state -> Bool in
                // Not past those who wait, or a large request would wait for good.
                guard state.waiting.isEmpty, bytes <= state.free else {
                    state.waiting.append((bytes, turn))
                    return false
                }
                state.free -= bytes
                return true
            }
            if isFree { turn.resume() }
        }
    }

    private func give(_ bytes: Int) {
        let next = state.withLock { state -> [CheckedContinuation<Void, Never>] in
            state.free += bytes
            var next: [CheckedContinuation<Void, Never>] = []
            while let first = state.waiting.first, first.bytes <= state.free {
                state.free -= first.bytes
                next.append(first.turn)
                state.waiting.removeFirst()
            }
            return next
        }
        for turn in next { turn.resume() }
    }
}
