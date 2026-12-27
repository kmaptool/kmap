import Foundation

/// The tiles a way's nodes are in: a fixed list, then a set once it is full.
struct TileClaims {
    /// Such a way is written whole even to 1 tile.
    private(set) var leavesTheMap = false
    /// Some of it is in the band of a tile that has no node of it.
    var isNearAnother = false
    private var sidesLeft = MapSides.all
    private var few = AreaHits()
    private var many: Set<UInt16>?

    /// Nil for a way to be written whole.
    var onlyTile: UInt16? { few.count == 1 && !leavesTheMap ? few.first : nil }

    var tiles: Set<UInt16> { many ?? Set(few.sorted) }

    /// Those of the map that all of it is on.
    var sides: MapSides { few.count == 0 ? sidesLeft : [] }

    mutating func leave(on sides: MapSides) {
        leavesTheMap = true
        sidesLeft.formIntersection(sides)
    }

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
