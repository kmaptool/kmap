import Foundation

/// A way that is not in 1 tile only.
struct WaySpan {
    /// Those with a node of it. None for a way beyond the map.
    let tiles: Set<UInt16>
    /// The 2 nodes of each segment that is in no 1 tile, bands aside, and so may cross others.
    let jumps: [(from: Int64, to: Int64)]
    /// Reaches every tile whose band it is in.
    let isShape: Bool
    /// Closed and no contour, so it may be filled, and too wide for the band of 1 tile. The band is
    /// no wider than the smallest tile, so a ring in it encloses none.
    let isWideRing: Bool
    /// Those of the map that all of it is on.
    let sides: MapSides
    let leavesTheMap: Bool

    var mayCrossMore: Bool { isWideRing || !jumps.isEmpty }

    var isNowhere: Bool { tiles.isEmpty && !mayCrossMore }
}
