import Foundation

/// A run, as `resolution 19-23` of a rule can have no gap.
struct ZoomWindow: Codable, Equatable {
    var finest: Int
    var coarsest: Int

    var rungs: ClosedRange<Int> { min(finest, coarsest)...max(finest, coarsest) }
    var count: Int { rungs.count }

    func contains(_ rung: Int) -> Bool { rungs.contains(rung) }
}
