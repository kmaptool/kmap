import Foundation

/// The tiles a way's nodes are in: a fixed list, then a set once it is full.
struct TileClaims {
    /// Such a way is written whole even to 1 tile.
    var leavesTheMap = false
    private var few = AreaHits()
    private var many: Set<UInt16>?

    /// Nil for a way to be written whole.
    var onlyTile: UInt16? { few.count == 1 && !leavesTheMap ? few.first : nil }

    var tiles: Set<UInt16> { many ?? Set(few.sorted) }

    mutating func claim(_ tile: UInt16) {
        if many != nil {
            many?.insert(tile)
        } else if few.count == AreaHits.capacity, !few.contains(tile) {
            many = Set(few.sorted).union([tile])
        } else {
            few.add(tile)
        }
    }
}
