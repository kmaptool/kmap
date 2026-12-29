import Foundation

/// Where a map draws: a box per finest subdivision, weighed by its RGN bytes. `tiles` is the ground
/// it covers. Both are within -180...180.
struct DrawnGround {
    let spots: [DrawnSpot]
    let tiles: [BBox]

    init(spots: [DrawnSpot], tiles: [BBox]) {
        self.spots = spots.flatMap { spot -> [DrawnSpot] in
            let sides = spot.box.sidesOf180
            guard sides.count > 1 else { return [DrawnSpot(box: sides[0], weight: spot.weight)] }
            let width = spot.box.maxLon - spot.box.minLon
            return sides.map { DrawnSpot(box: $0, weight: spot.weight * ($0.maxLon - $0.minLon) / width) }
        }
        self.tiles = tiles.flatMap(\.sidesOf180)
    }

    init(of img: URL) {
        let directory = ImgContainer.directory(of: img)
        let sizes = Dictionary(
            directory.filter { $0.ext.uppercased() == "RGN" }.map { ($0.name, Double($0.size)) },
            uniquingKeysWith: max
        )
        let trees = Dictionary(
            directory.filter { $0.ext.uppercased() == "TRE" }.map { ($0.name, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let tiles = MapTiles.of(img, files: directory)
        let boxes = tiles.map(\.box)
        // A tile with no data at the detail level is 1 box weighed by its RGN size.
        var spots = Lanes.map(tiles.count) { at -> [DrawnSpot] in
            let detail = trees[tiles[at].name].map { Self.detail(of: $0, in: img, within: boxes[at]) } ?? []
            return detail.isEmpty ? [DrawnSpot(box: boxes[at], weight: sizes[tiles[at].name] ?? 0)] : detail
        }.flatMap { $0 }
        // All weights are 0: weighed by area, which is less exact at border tiles.
        if spots.allSatisfy({ $0.weight <= 0 }) {
            spots = spots.map { DrawnSpot(box: $0.box, weight: max($0.box.squareDegrees, 1e-9)) }
        }
        self.init(spots: spots, tiles: boxes)
    }

    private static func detail(of tre: ImgSubFile, in img: URL, within tile: BBox) -> [DrawnSpot] {
        guard let data = ImgContainer.read(tre, from: img), let tree = try? SubdivisionTree(data, tile: tre.name)
        else { return [] }
        let middle = (tile.minLon + tile.maxLon) / 2
        return tree.subdivisions.compactMap { division -> DrawnSpot? in
            guard division.level == 0, division.dataBytes > 0 else { return nil }
            // A tile across 180 deg states its east edge past 180; its subdivisions do not.
            let box = division.box.turned(toward: middle)
            let cut = BBox(
                minLon: max(box.minLon, tile.minLon),
                minLat: max(box.minLat, tile.minLat),
                maxLon: min(box.maxLon, tile.maxLon),
                maxLat: min(box.maxLat, tile.maxLat)
            )
            return DrawnSpot(box: cut.isValid ? cut : tile, weight: Double(division.dataBytes))
        }
    }
}
