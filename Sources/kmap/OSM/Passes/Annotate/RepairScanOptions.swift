import Foundation

struct RepairScanOptions: Sendable {
    /// Metres. 0 leaves the roads as they are.
    var radius: Double = 0
    /// Closes a gap with an obstacle in it by a link.
    var bridgesObstacles = false
    var terrain = TerrainSource.folders([])
    /// The ground the extract was cut to.
    var outline: RegionOutline?
    /// The repairs of the regions before.
    var earlier: Gate<RegionRepairs>?
    /// Whether a region is planned after this one.
    var hasNext = false
    var inventedIDs = InventedIDs.slice(ofRegion: 0)

    var isOn: Bool { radius > 0 }
}
