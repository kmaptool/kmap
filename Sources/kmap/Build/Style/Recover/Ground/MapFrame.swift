import Foundation

enum MapFrame {
    /// From the tiles' headers alone. Tiles either side of 180 deg give a frame across it, its
    /// east edge past 180.
    static func of(_ img: URL) -> BBox {
        around(
            MapCoverage.tiles(in: img).map {
                BBox(minLon: $0.minLon, minLat: $0.minLat, maxLon: $0.maxLon, maxLat: $0.maxLat)
            }
        )
    }

    static func around(_ tiles: [BBox]) -> BBox {
        let sides = tiles.flatMap(\.sidesOf180).filter(\.isValid)
        var frame = BBox.empty
        for side in sides {
            frame.extend(lon: side.minLon, lat: side.minLat)
            frame.extend(lon: side.maxLon, lat: side.maxLat)
        }
        // The widest gap between the tiles: the map is the rest of the circle, through 180 deg.
        if let gap = LongitudeCircle.gapInside(sides.map { ($0.minLon, $0.maxLon) }) {
            frame.minLon = gap.east
            frame.maxLon = gap.west + 360
        }
        return frame
    }
}
