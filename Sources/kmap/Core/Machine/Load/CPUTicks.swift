/// The time of all cores since the start of the computer, in the units of the platform.
struct CPUTicks: Equatable {
    var busy: UInt64
    var total: UInt64

    /// 0...1. Nil where the counters did not advance: 2 readings in 1 tick, or an overflow.
    func busyShare(since previous: CPUTicks) -> Double? {
        guard total > previous.total, busy >= previous.busy else { return nil }
        return min(1, max(0, Double(busy - previous.busy) / Double(total - previous.total)))
    }
}
