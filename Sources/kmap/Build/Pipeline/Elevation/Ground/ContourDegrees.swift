import Foundation

enum ContourDegrees {
    static func of(_ regions: [Region], fallback: BBox) -> [BBox] {
        let merged = onePerDegree(regions.flatMap { $0.boxes.flatMap { degrees(of: $0) } })
        return merged.isEmpty ? degrees(of: fallback) : merged
    }

    /// Regions overlap along the border, and pieces traced apart would each draw that strip.
    static func onePerDegree(_ pieces: [BBox]) -> [BBox] {
        var order: [String] = []
        var merged: [String: BBox] = [:]
        for piece in pieces {
            let name = HGTName.of(lat: Int(piece.minLat.rounded(.down)), lon: Int(piece.minLon.rounded(.down)))
            if let had = merged[name] {
                merged[name] = BBox(
                    minLon: min(had.minLon, piece.minLon),
                    minLat: min(had.minLat, piece.minLat),
                    maxLon: max(had.maxLon, piece.maxLon),
                    maxLat: max(had.maxLat, piece.maxLat)
                )
            } else {
                order.append(name)
                merged[name] = piece
            }
        }
        return order.compactMap { merged[$0] }
    }

    private static func degrees(of bbox: BBox) -> [BBox] {
        let snapped = bbox.snappedOutward()
        // About 2 km, so contours run past the border and meet a neighbouring map's.
        let margin = 0.02
        let clip = BBox(
            minLon: bbox.minLon - margin,
            minLat: bbox.minLat - margin,
            maxLon: bbox.maxLon + margin,
            maxLat: bbox.maxLat + margin
        )

        var cells: [BBox] = []
        var lat = snapped.minLat
        while lat < snapped.maxLat {
            var lon = snapped.minLon
            while lon < snapped.maxLon {
                let cell = BBox(
                    minLon: max(lon, clip.minLon),
                    minLat: max(lat, clip.minLat),
                    maxLon: min(lon + 1, clip.maxLon),
                    maxLat: min(lat + 1, clip.maxLat)
                )
                // A cell the region only grazes can clip to nothing.
                if cell.maxLon - cell.minLon > 0.001, cell.maxLat - cell.minLat > 0.001 {
                    cells.append(cell)
                }
                lon += 1
            }
            lat += 1
        }
        return cells
    }
}
