import Foundation

/// Where a map draws: a box per finest subdivision, weighed by its RGN bytes. `tiles` is the
/// ground it covers. Both lie within -180...180, split at 180 deg.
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
        let tiles = MapCoverage.tiles(in: img)
        let boxes = tiles.map { BBox(minLon: $0.minLon, minLat: $0.minLat, maxLon: $0.maxLon, maxLat: $0.maxLat) }
        // A tile with no data at the detail level is 1 box weighed by its RGN size.
        var spots = Lanes.map(tiles.count) { at -> [DrawnSpot] in
            let detail = trees[tiles[at].name].map { Self.detail(of: $0, in: img, within: boxes[at]) } ?? []
            return detail.isEmpty ? [DrawnSpot(box: boxes[at], weight: sizes[tiles[at].name] ?? 0)] : detail
        }.flatMap { $0 }
        // Nothing weighs anything: weighed by area instead, wrong at border tiles but never all
        // zeros.
        if spots.allSatisfy({ $0.weight <= 0 }) {
            spots = spots.map { DrawnSpot(box: $0.box, weight: max($0.box.squareDegrees, 1e-9)) }
        }
        self.init(spots: spots, tiles: boxes)
    }

    private static func detail(of tre: ImgContainer.SubFile, in img: URL, within tile: BBox) -> [DrawnSpot] {
        guard let data = ImgContainer.read(tre, from: img), let tree = try? SubdivisionTree(data, tile: tre.name)
        else { return [] }
        let middle = (tile.minLon + tile.maxLon) / 2
        return tree.subdivisions.compactMap { division -> DrawnSpot? in
            guard division.level == 0, division.dataBytes > 0 else { return nil }
            var box = division.box
            // A tile across 180 deg states its east edge past 180; its subdivisions do not.
            let turn = ((middle - (box.minLon + box.maxLon) / 2) / 360).rounded() * 360
            box.minLon += turn
            box.maxLon += turn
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
