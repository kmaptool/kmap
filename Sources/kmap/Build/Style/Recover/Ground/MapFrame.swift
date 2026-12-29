import Foundation

enum MapFrame {
    /// From the headers of the tiles. Across 180 deg the east edge is past 180.
    static func of(_ img: URL) -> BBox {
        around(MapTiles.of(img).map(\.box))
    }

    static func around(_ tiles: [BBox]) -> BBox {
        let sides = tiles.flatMap(\.sidesOf180).filter(\.isValid)
        var frame = sides.reduce(BBox.empty) { $0.union($1) }
        // The widest gap between the tiles. The map is the rest of the circle.
        if let gap = LongitudeCircle.gapInside(sides.map { ($0.minLon, $0.maxLon) }) {
            frame.minLon = gap.east
            frame.maxLon = gap.west + 360
        }
        return frame
    }
}
