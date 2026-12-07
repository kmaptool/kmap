import Foundation

/// A cell to convert and the tiles of GEDTM30 under it.
struct GEDTMCellNeed: Sendable {
    let cell: (lat: Int, lon: Int)
    let tiles: [Int]
}
