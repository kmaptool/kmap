import Foundation

/// The box round points, its edges included.
struct PointBox {
    private var minLat = Int32.max, minLon = Int32.max
    private var maxLat = Int32.min, maxLon = Int32.min

    init<Points: Sequence>(round points: Points) where Points.Element == MapPoint {
        for point in points { extend(to: point) }
    }

    var centre: MapPoint { MapPoint(lat: (minLat + maxLat) / 2, lon: (minLon + maxLon) / 2) }

    /// False for a box round nothing.
    func meets(_ area: TileArea) -> Bool {
        minLat < area.maxLat && maxLat >= area.minLat && minLon < area.maxLon && maxLon >= area.minLon
    }

    private mutating func extend(to point: MapPoint) {
        minLat = min(minLat, point.lat)
        minLon = min(minLon, point.lon)
        maxLat = max(maxLat, point.lat)
        maxLon = max(maxLon, point.lon)
    }
}
