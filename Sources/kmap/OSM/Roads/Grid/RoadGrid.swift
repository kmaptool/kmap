import Foundation

/// Cells of a grid over the extract. A key has the row in its high half and the column in its low.
enum RoadGrid {
    /// About 55 m of latitude, wider than a gap to close.
    static let cellDegrees = 0.0005

    private static let latShift = 32
    private static let lowHalf: Int64 = 0xFFFF_FFFF
    /// Puts the columns in the middle of their half: a neighbour of column 0 or -1 would borrow
    /// from the row.
    private static let lonBias: Int64 = 0x8000_0000
    /// Near a pole a cell has nearly no width.
    private static let widestSpan = 64
    /// The cells of a 3 by 3 square.
    private static let neighbourhood = 9

    static func row(_ lat: Double, _ cell: Double) -> Int64 {
        Int64((lat / cell).rounded(.down))
    }

    static func key(_ lat: Double, _ lon: Double, _ cell: Double) -> Int64 {
        let x = Int64((lon / cell).rounded(.down))
        return row(lat, cell) << latShift | ((x &+ lonBias) & lowHalf)
    }

    static func neighbour(of key: Int64, dy: Int, dx: Int) -> Int64 {
        key &+ (Int64(dy) << latShift) &+ Int64(dx)
    }

    /// The cells each way that `reach` metres cross, at least 1. A cell of longitude is narrower
    /// towards the poles.
    static func span(_ reach: Double, cell: Double, lat: Double) -> (dy: Int, dx: Int) {
        func count(_ size: Double) -> Int {
            guard size > 0, reach > 0 else { return 1 }
            // Limited as a Double: 1e30 metres are past every Int.
            let cells = (reach / size).rounded(.up)
            guard cells.isFinite else { return widestSpan }
            return max(1, Int(min(cells, Double(widestSpan))))
        }
        return (count(cell * GroundMetres.perDegree), count(cell * GroundMetres.perLonDegree(at: lat)))
    }

    /// The cells of a segment, at steps of 1 cell or less. One with a corner cut may be missing:
    /// a search looks in the cells beside too.
    static func cells(
        _ alat: Double,
        _ alon: Double,
        _ blat: Double,
        _ blon: Double,
        _ cell: Double,
        _ body: (Int64) -> Void
    ) {
        let steps = Int(max(abs(blat - alat), abs(blon - alon)) / cell) + 1
        var last: Int64 = .min
        for step in 0...steps {
            let u = Double(step) / Double(steps)
            let here = key(alat + u * (blat - alat), alon + u * (blon - alon), cell)
            if here != last {
                last = here
                body(here)
            }
        }
    }

    /// The cells round every end: 3 by 3, or as many more as `reach` metres cross.
    static func cells(
        around ends: [RoadEnd],
        of network: RoadNetwork,
        cell: Double,
        reach: Double = 0
    ) -> CellTable {
        var cells: [Int64] = []
        cells.reserveCapacity(ends.count * neighbourhood)
        for end in ends {
            let at = network.point(of: end)
            let span = span(reach, cell: cell, lat: network.lat[at])
            cells += square(span, round: key(network.lat[at], network.lon[at], cell))
        }
        return CellTable(keys: cells)
    }

    /// The cells round the last segments of the ways, also where an end moves by `reach` metres, and
    /// round some places.
    static func cells(
        roundLastSegmentsAt ends: [RoadEnd],
        and places: [(lat: Double, lon: Double)],
        of network: RoadNetwork,
        cell: Double,
        reach: Double
    ) -> CellTable {
        var found: [Int64] = []
        found.reserveCapacity(ends.count * neighbourhood)
        for end in ends {
            let at = network.point(of: end), next = end.atEnd ? at - 1 : at + 1
            let span = span(reach, cell: cell, lat: network.lat[at])
            cells(network.lat[at], network.lon[at], network.lat[next], network.lon[next], cell) {
                found += square(span, round: $0)
            }
        }
        for place in places { found += square((1, 1), round: key(place.lat, place.lon, cell)) }
        return CellTable(keys: found)
    }

    private static func square(_ span: (dy: Int, dx: Int), round here: Int64) -> [Int64] {
        (-span.dy...span.dy).flatMap { dy in
            (-span.dx...span.dx).map { neighbour(of: here, dy: dy, dx: $0) }
        }
    }
}
