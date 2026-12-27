import Foundation

/// The loose ends by bands of latitude with an equal share of them each, for the bands to be probed
/// side by side.
struct LooseEndBands {
    /// So that an uneven band does not leave the other cores idle.
    private static let perCore = 4
    /// Rows past the edges of a band. A segment passes within 1 row of the cells of an end; the
    /// other is for rounding.
    private static let rowSlack: Int64 = 2

    /// The ends of each band, filed in every cell from which a segment is within reach.
    let tables: [CellTable]
    /// The first row of each band, then `Int64.max`.
    private let cuts: [Int64]

    init(_ ends: [RoadEnd], of network: RoadNetwork, reach: Double) {
        let cell = RoadGrid.cellDegrees
        let places = ends.map { end in
            let at = network.point(of: end)
            return (lat: network.lat[at], lon: network.lon[at])
        }
        let rows = places.map { RoadGrid.row($0.lat, cell) }
        let cuts = Self.cuts(rows)
        var keys = [[Int64]](repeating: [], count: cuts.count - 1)
        var owners = [[Int32]](repeating: [], count: cuts.count - 1)
        for (i, place) in places.enumerated() {
            var band = 0
            while rows[i] >= cuts[band + 1] { band += 1 }
            let home = RoadGrid.key(place.lat, place.lon, cell)
            let span = RoadGrid.span(reach, cell: cell, lat: place.lat)
            for dy in -span.dy...span.dy {
                for dx in -span.dx...span.dx {
                    keys[band].append(RoadGrid.neighbour(of: home, dy: dy, dx: dx))
                    owners[band].append(Int32(i))
                }
            }
        }
        self.cuts = cuts
        tables = zip(keys, owners).map { CellTable(keys: $0, values: $1) }
    }

    var count: Int { tables.count }

    /// The rows whose segments may reach the ends of a band.
    func rows(of band: Int) -> ClosedRange<Int64> {
        let next = cuts[band + 1]
        return cuts[band] - Self.rowSlack...(next == .max ? .max : next + Self.rowSlack)
    }

    /// A band is never empty.
    private static func cuts(_ rows: [Int64]) -> [Int64] {
        let ordered = rows.sorted()
        let count = min(ordered.count, Machine.cores * perCore)
        var cuts: [Int64] = []
        for band in 0..<count {
            let cut = ordered[band * ordered.count / count]
            if cuts.last != cut { cuts.append(cut) }
        }
        cuts.append(.max)
        return cuts
    }
}
