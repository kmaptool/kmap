import Foundation

/// Holes between the tiles of a map. The sea fill and the DEM are part of a tile, so a point in
/// no tile draws blank. Each separate part of the map is sampled within its own box: the ground
/// between 2 far parts is not a hole.
enum MapCoverage {
    /// A finer one would not move a longitude, which runs to 540 past the 180th meridian.
    static let finestStep = (540.0).ulp

    struct Tile {
        let name: String
        let minLat: Double, minLon: Double
        let maxLat: Double, maxLon: Double

        func holds(lat: Double, lon: Double) -> Bool {
            lat >= minLat && lat <= maxLat && lon >= minLon && lon <= maxLon
        }
    }

    struct Report {
        var tiles: [Tile]
        var minLat: Double, minLon: Double
        var maxLat: Double, maxLon: Double
        var sampled: Int
        var holes: [(lat: Double, lon: Double)]
    }

    /// A full circle is 2^24 units.
    static func degrees(_ raw: Int32) -> Double {
        Double(raw) * 360 / Double(1 << 24)
    }

    /// Little-endian.
    static func signed24(_ bytes: [UInt8], at offset: Int) -> Int32? {
        guard offset + 2 < bytes.count else { return nil }
        let value =
            Int32(bytes[offset]) | Int32(bytes[offset + 1]) << 8
            | Int32(bytes[offset + 2]) << 16
        return value & 0x80_0000 != 0 ? value - (1 << 24) : value
    }

    /// The bounds are at 0x15: north, east, south, west. Nil where this is not a TRE.
    static func bounds(
        ofTRE header: [UInt8]
    ) -> (minLat: Double, minLon: Double, maxLat: Double, maxLon: Double)? {
        guard header.count >= 0x21 else { return nil }
        let name = String(decoding: header[2..<12], as: UTF8.self)
        guard name == "GARMIN TRE" else { return nil }
        guard let maxLat = signed24(header, at: 0x15),
            var maxLon = signed24(header, at: 0x18),
            let minLat = signed24(header, at: 0x1B),
            let minLon = signed24(header, at: 0x1E)
        else { return nil }
        // An east edge not east of the west edge wraps past 180 deg.
        if maxLon <= minLon { maxLon += 1 << 24 }
        return (degrees(minLat), degrees(minLon), degrees(maxLat), degrees(maxLon))
    }

    static func tiles(in url: URL) -> [Tile] {
        var out: [Tile] = []
        for file in ImgContainer.directory(of: url) where file.ext.uppercased() == "TRE" {
            // The first 2 bytes are the length of the header.
            guard let opening = ImgContainer.read(file, from: url, offset: 0, length: 2),
                opening.count >= 2
            else { continue }
            let length = Int(opening[0]) | Int(opening[1]) << 8
            guard length >= 0x21,
                let header = ImgContainer.read(file, from: url, offset: 0, length: length),
                let box = bounds(ofTRE: [UInt8](header))
            else { continue }
            out.append(
                Tile(
                    name: file.name,
                    minLat: box.minLat,
                    minLon: box.minLon,
                    maxLat: box.maxLat,
                    maxLon: box.maxLon
                )
            )
        }
        return withoutOverview(out).sorted { $0.name < $1.name }
    }

    /// The box of an overview is that of the whole map and would cover every gap.
    static func withoutOverview(_ tiles: [Tile]) -> [Tile] {
        guard tiles.count > 1 else { return tiles }
        func holdsAll(_ outer: Tile) -> Bool {
            tiles.allSatisfy { other in
                // West of the outer box is past 180 deg for a box over the seam.
                let shift = other.minLon < outer.minLon ? 360.0 : 0
                return other.name == outer.name
                    || (other.minLat >= outer.minLat && other.maxLat <= outer.maxLat
                        && other.minLon + shift >= outer.minLon && other.maxLon + shift <= outer.maxLon)
            }
        }
        let kept = tiles.filter { !holdsAll($0) }
        // Equal boxes, as of a single tile and its overview: none is left out.
        return kept.isEmpty ? tiles : kept
    }

    /// The grid is offset by half a step, off the edges shared by tiles.
    /// Across 180 deg the reported frame runs over the seam.
    static func check(_ tiles: [Tile], step: Double = 0.25) -> Report? {
        let frame = ground(of: tiles)
        guard step >= finestStep, let first = frame.first, let last = frame.last,
            let minLat = tiles.map(\.minLat).min(),
            let maxLat = tiles.map(\.maxLat).max()
        else { return nil }

        /// A box narrower than a step is sampled at its middle.
        func start(from low: Double, to high: Double) -> Double { low + min(step, high - low) / 2 }
        var sampled = 0
        var holes: [(lat: Double, lon: Double)] = []
        for box in parts(of: tiles).flatMap(ground) {
            var lat = start(from: box.minLat, to: box.maxLat)
            while lat < box.maxLat {
                var lon = start(from: box.minLon, to: box.maxLon)
                while lon < box.maxLon {
                    sampled += 1
                    if !tiles.contains(where: { $0.holds(lat: lat, lon: lon) }) {
                        holes.append((lat, lon))
                    }
                    lon += step
                }
                lat += step
            }
        }
        return Report(
            tiles: tiles,
            minLat: minLat,
            minLon: last.minLon,
            maxLat: maxLat,
            maxLon: first.maxLon,
            sampled: sampled,
            holes: holes
        )
    }

    /// The tiles of each separate part of the map.
    static func parts(of tiles: [Tile]) -> [[Tile]] {
        let cells = tiles.map {
            GridRect(
                covering: TileArea(
                    bbox: BBox(minLon: $0.minLon, minLat: $0.minLat, maxLon: $0.maxLon, maxLat: $0.maxLat)
                )
            )
        }
        return GroundPart.parts(of: cells).map { part in
            zip(tiles, cells).filter { part.contains(lat: $1.minLat, lon: $1.minLon) }.map(\.0)
        }
    }

    /// 1 box around the tiles, or 1 on each side of 180 deg.
    static func ground(
        of tiles: [Tile]
    ) -> [(minLat: Double, minLon: Double, maxLat: Double, maxLon: Double)] {
        func box(_ some: [Tile]) -> (Double, Double, Double, Double) {
            (
                some.map(\.minLat).min() ?? 0, some.map(\.minLon).min() ?? 0,
                some.map(\.maxLat).max() ?? 0, some.map(\.maxLon).max() ?? 0
            )
        }
        guard !tiles.isEmpty else { return [] }
        guard let gap = LongitudeCircle.gapInside(tiles.map { ($0.minLon, $0.maxLon) }) else { return [box(tiles)] }
        return [box(tiles.filter { $0.maxLon <= gap.west }), box(tiles.filter { $0.minLon >= gap.east })]
    }
}
