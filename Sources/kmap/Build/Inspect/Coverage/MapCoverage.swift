import Foundation

/// Holes between the tiles of a map, which a device leaves blank. Each separate part of the map is
/// sampled within its own box.
enum MapCoverage {
    /// A finer one would not move a longitude, which runs to 540 past the 180th meridian.
    static let finestStep = (540.0).ulp

    /// The grid is offset by half a step, off the edges shared by tiles.
    static func check(_ tiles: [TileBox], step: Double = 0.25) -> CoverageReport? {
        let boxes = tiles.map(\.box)
        let sides = ground(of: boxes)
        guard step >= finestStep, let first = sides.first, let last = sides.last else { return nil }
        var frame = around(boxes)
        frame.minLon = last.minLon
        frame.maxLon = first.maxLon

        /// A box narrower than a step is sampled at its middle.
        func start(from low: Double, to high: Double) -> Double { low + min(step, high - low) / 2 }
        var sampled = 0
        var holes: [(lat: Double, lon: Double)] = []
        for box in parts(of: tiles).flatMap({ ground(of: $0.map(\.box)) }) {
            var lat = start(from: box.minLat, to: box.maxLat)
            while lat < box.maxLat {
                var lon = start(from: box.minLon, to: box.maxLon)
                while lon < box.maxLon {
                    sampled += 1
                    if !boxes.contains(where: { $0.contains(lat: lat, lon: lon) }) { holes.append((lat, lon)) }
                    lon += step
                }
                lat += step
            }
        }
        return CoverageReport(tiles: tiles, frame: frame, sampled: sampled, holes: holes)
    }

    /// The tiles of each separate part of the map.
    static func parts(of tiles: [TileBox]) -> [[TileBox]] {
        let cells = tiles.map { GridRect(covering: TileArea(bbox: $0.box)) }
        return GroundPart.parts(of: cells).map { part in
            zip(tiles, cells).filter { part.contains(lat: $1.minLat, lon: $1.minLon) }.map(\.0)
        }
    }

    /// 1 box around the tiles, or 1 on each side of 180 deg.
    static func ground(of tiles: [BBox]) -> [BBox] {
        guard !tiles.isEmpty else { return [] }
        guard let gap = LongitudeCircle.gapInside(tiles.map { ($0.minLon, $0.maxLon) }) else { return [around(tiles)] }
        return [around(tiles.filter { $0.maxLon <= gap.west }), around(tiles.filter { $0.minLon >= gap.east })]
    }

    private static func around(_ tiles: [BBox]) -> BBox { tiles.reduce(.empty) { $0.union($1) } }
}
