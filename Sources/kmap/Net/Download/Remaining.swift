import Foundation

/// The time left of a download, by the rate since its start.
enum Remaining {
    /// In seconds. Before it the connections are still opening, and the rate says little.
    static let settlesAfter: TimeInterval = 1

    /// Nil where there is no rate yet, or nothing is left.
    /// - Parameter alreadyOnDisk: the bytes of `received` from an earlier run. They are not in the
    ///   rate.
    static func seconds(
        received: Int64,
        total: Int64,
        elapsed: TimeInterval,
        alreadyOnDisk: Int64 = 0
    ) -> Double? {
        guard elapsed > settlesAfter else { return nil }
        let fetched = Double(received - alreadyOnDisk)
        guard fetched > 0 else { return nil }
        let rate = fetched / elapsed
        let left = Double(total - received)
        guard left > 0, rate > 0 else { return nil }
        let seconds = left / rate
        return seconds.isFinite ? seconds : nil
    }
}
