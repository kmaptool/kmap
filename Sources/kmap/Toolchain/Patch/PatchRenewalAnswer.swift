/// The outcome or a stop, whichever is first.
final class PatchRenewalAnswer: Sendable {
    typealias Waiter = CheckedContinuation<PatchRebuild.Outcome, Never>

    private let state = Locked<(given: PatchRebuild.Outcome?, waiter: Waiter?)>((nil, nil))

    func wait(_ waiter: Waiter) {
        let given = state.withLock { state in
            if state.given == nil { state.waiter = waiter }
            return state.given
        }
        if let given { waiter.resume(returning: given) }
    }

    /// Returns whether this was the first answer.
    @discardableResult
    func give(_ outcome: PatchRebuild.Outcome) -> Bool {
        let (isFirst, waiter) = state.withLock { state in
            guard state.given == nil else { return (false, Waiter?.none) }
            defer { state = (outcome, nil) }
            return (true, state.waiter)
        }
        waiter?.resume(returning: outcome)
        return isFirst
    }
}
