import Foundation

/// What a source will cost to download, as far as it can be known.
struct ElevationEstimate: Equatable {
    let source: String
    /// Of the map.
    let cells: Int
    /// Of those, on disk already.
    let cached: Int
    /// Of the map, on disk from this source or one before it.
    let held: Int
    /// Of those, not on disk nor in a source before this one.
    let wanted: Int
    /// Of those, the ones the source has. The rest are open sea or not surveyed, and cost nothing.
    let published: Int
    /// Nil where the size is not known.
    let bytes: Int64?
    /// False where the size is the mean of `sampled` files times their number.
    let exact: Bool
    /// Files whose size was requested.
    let sampled: Int
    /// Archives to download, of a source published by zones.
    let archives: Int
    let note: String?

    /// To download from all the sources, and whether the size of each is known.
    static func total(of estimates: [Self]) -> (bytes: Int64, isWhole: Bool) {
        let bytes = estimates.reduce(Int64(0)) { sum, estimate in
            let (next, isTooMuch) = sum.addingReportingOverflow(max(0, estimate.bytes ?? 0))
            return isTooMuch ? .max : next
        }
        return (bytes, estimates.allSatisfy { $0.wanted == 0 || $0.bytes != nil })
    }
}
