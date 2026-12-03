import Foundation

/// The tiles of what is written beyond the tile it lies in, by the number of a set.
struct SplitPlan {
    var nodeTiles = ExtraTiles()
    var wayTiles: [Int64: Int32] = [:]
    var relationTiles: [Int64: Int32] = [:]
    var sets = PackedSets()
}
