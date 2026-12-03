import Foundation

/// Whether a built map's tiles cover the ground they claim, or leave holes in it. A tile
/// states its bounds in its TRE header and carries the sea fill and the DEM, so a point
/// inside the map's box that falls in no tile draws blank. The boxes sampled are those
/// around the tiles themselves, 1 for each part of the map that stands apart: the fringe of a
/// region is not a hole, nor is the ground between 2 far ones.
enum MapCoverage {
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

    /// Garmin's 24-bit angle: a full circle divided into 2^24.
    static func degrees(_ raw: Int32) -> Double {
        Double(raw) * 360 / Double(1 << 24)
    }

    /// A signed 24-bit little-endian value.
    static func signed24(_ bytes: [UInt8], at offset: Int) -> Int32? {
        guard offset + 2 < bytes.count else { return nil }
        let value =
            Int32(bytes[offset]) | Int32(bytes[offset + 1]) << 8
            | Int32(bytes[offset + 2]) << 16
        return value & 0x80_0000 != 0 ? value - (1 << 24) : value
    }

    /// The bounds a TRE header states, or nil where this is not a TRE.
    ///
    /// The header opens with its own length and the words `GARMIN TRE`; the four corners
    /// sit at 0x15 in the order north, east, south, west.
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

    /// Every map tile in a container, with the ground it claims.
    static func tiles(in url: URL) -> [Tile] {
        var out: [Tile] = []
        for file in ImgContainer.directory(of: url) where file.ext.uppercased() == "TRE" {
            // The header states its own length in its first two bytes; two is enough to
            // learn how much to read.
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

    /// The tiles less an overview: one whose box holds every other's states the whole
    /// map's box, and counted it would cover every gap between the others.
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
        // Every box the same, as a 1-tile map's tile and its overview: none is left out.
        return kept.isEmpty ? tiles : kept
    }

    /// Samples the ground the tiles claim and reports every point no tile holds.
    ///
    /// The grid is offset by half a step so a sample never lands exactly on a shared
    /// edge, where both neighbours claim it and a gap of nothing would read as covered.
    /// Across 180 deg the frame reported runs over the seam, as the overview's does.
    static func check(_ tiles: [Tile], step: Double = 0.25) -> Report? {
        let frame = ground(of: tiles)
        guard step > 0, let first = frame.first, let last = frame.last,
            let minLat = tiles.map(\.minLat).min(),
            let maxLat = tiles.map(\.maxLat).max()
        else { return nil }

        var sampled = 0
        var holes: [(lat: Double, lon: Double)] = []
        for box in parts(of: tiles).flatMap(ground) {
            var lat = box.minLat + step / 2
            while lat < box.maxLat {
                var lon = box.minLon + step / 2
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

    /// The tiles of each part of the map that stands apart.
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

    /// The box round the tiles, or round each side of 180 deg for a map across it.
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
