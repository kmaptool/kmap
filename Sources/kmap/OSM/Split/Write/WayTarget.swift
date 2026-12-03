import Foundation

/// Where a way is written: most go to 1 tile.
enum WayTarget: Equatable {
    case one(UInt16)
    /// The number of a set in the plan.
    case set(Int32)
}
