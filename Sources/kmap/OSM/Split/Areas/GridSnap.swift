import Foundation

/// Moves the edges of given areas onto the alignment grid.
enum GridSnap {
    /// Outwards, to keep the ground. Where 1 area ends and another starts within a cell, both
    /// go to the nearest line: areas that meet still do and none comes to overlap, at the cost
    /// of up to half a cell where the 2 do not face each other.
    static func snapped(_ areas: [TileArea]) -> [TileArea] {
        guard !areas.allSatisfy(\.isOnGrid) else { return areas }
        let lats = GridEdges(lows: areas.map(\.minLat), highs: areas.map(\.maxLat))
        let lons = GridEdges(lows: areas.map(\.minLon), highs: areas.map(\.maxLon))
        return areas.map {
            TileArea(
                minLat: lats.snapped(low: $0.minLat),
                minLon: lons.snapped(low: $0.minLon),
                maxLat: lats.snapped(high: $0.maxLat),
                maxLon: lons.snapped(high: $0.maxLon)
            )
        }
    }
}
