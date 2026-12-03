import Foundation

/// Where a pass sends an object: most go to 1 tile.
enum TileTarget: Equatable {
    case one(UInt16)
    /// A place in the pass's own `spans`.
    case span(Int32)
}
