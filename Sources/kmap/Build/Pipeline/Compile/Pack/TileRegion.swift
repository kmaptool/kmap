import Foundation

/// Tile boundaries ignore borders.
struct TileRegion {
    let regions: [Region]

    /// The smallest holding the tile's centre: Andorra lies within Spain's box. Between 2, the one
    /// whose boxes it overlaps most, else the nearest.
    func id(of box: BBox) -> String? {
        let lat = (box.minLat + box.maxLat) / 2, lon = (box.minLon + box.maxLon) / 2
        let holders = regions.filter { $0.holds(lat: lat, lon: lon) }
        if let smallest = holders.min(by: { Self.area($0) < Self.area($1) }) { return smallest.id }
        var nearest: (id: String, distance: Double)?
        var most: (id: String, area: Double)?
        for region in regions {
            var overlap = 0.0
            for part in region.boxes where part.isValid {
                let height = min(part.maxLat, box.maxLat) - max(part.minLat, box.minLat)
                let width = min(part.maxLon, box.maxLon) - max(part.minLon, box.minLon)
                if height > 0, width > 0 { overlap += height * width }
                let away = part.contains(lat: lat, lon: lon) ? 0 : part.distance(toLat: lat, lon: lon)
                if away < (nearest?.distance ?? .infinity) { nearest = (region.id, away) }
            }
            if overlap > (most?.area ?? 0) { most = (region.id, overlap) }
        }
        return most?.id ?? nearest?.id ?? regions.first?.id
    }

    /// Each box at its own latitude, so a northern region is not taken for a larger one.
    private static func area(_ region: Region) -> Double {
        region.boxes.filter(\.isValid).reduce(0) { sum, box in
            sum + (box.maxLat - box.minLat) * (box.maxLon - box.minLon)
                * cos((box.minLat + box.maxLat) / 2 * .pi / 180)
        }
    }
}
