import Foundation

/// A run, as `resolution 19-23` of a rule can have no gap.
struct ZoomWindow: Codable, Equatable {
    var finest: Int
    var coarsest: Int

    var rungs: ClosedRange<Int> { min(finest, coarsest)...max(finest, coarsest) }
    var count: Int { rungs.count }

    func contains(_ rung: Int) -> Bool { rungs.contains(rung) }

    /// With `rung` added or removed. The gap up to an added one is filled. Removing from the middle
    /// drops the shorter side.
    /// - Returns: nil where nothing is left.
    func toggling(_ rung: Int) -> ZoomWindow? {
        let low = rungs.lowerBound, high = rungs.upperBound
        guard contains(rung) else { return ZoomWindow(finest: min(low, rung), coarsest: max(high, rung)) }
        guard count > 1 else { return nil }
        let dropsLower = rung == low || (rung != high && rung - low <= high - rung)
        return dropsLower
            ? ZoomWindow(finest: rung + 1, coarsest: high) : ZoomWindow(finest: low, coarsest: rung - 1)
    }
}
