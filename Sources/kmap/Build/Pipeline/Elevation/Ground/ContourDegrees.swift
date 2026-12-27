import Foundation

enum ContourDegrees {
    static func of(_ regions: [Region], fallback: BBox) -> [BBox] {
        let merged = onePerDegree(regions.flatMap { $0.boxes.flatMap { degrees(of: $0) } })
        return merged.isEmpty ? degrees(of: fallback) : merged
    }

    /// Regions overlap along the border, and pieces traced apart would each draw that strip.
    static func onePerDegree(_ pieces: [BBox]) -> [BBox] {
        var order: [DegreeCell] = []
        var merged: [DegreeCell: BBox] = [:]
        for piece in pieces {
            let cell = DegreeCell(holding: piece.minLat, piece.minLon)
            if let had = merged[cell] {
                merged[cell] = BBox(
                    minLon: min(had.minLon, piece.minLon),
                    minLat: min(had.minLat, piece.minLat),
                    maxLon: max(had.maxLon, piece.maxLon),
                    maxLat: max(had.maxLat, piece.maxLat)
                )
            } else {
                order.append(cell)
                merged[cell] = piece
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
                cells.append(
                    BBox(
                        minLon: max(lon, clip.minLon),
                        minLat: max(lat, clip.minLat),
                        maxLon: min(lon + 1, clip.maxLon),
                        maxLat: min(lat + 1, clip.maxLat)
                    )
                )
                lon += 1
            }
            lat += 1
        }
        return cells
    }
}
