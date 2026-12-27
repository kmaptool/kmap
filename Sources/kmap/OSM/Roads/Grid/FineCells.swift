import Foundation

/// The cells for what is centimetres apart, of about 90 m: most segments are in 1 or 2.
enum FineCells {
    private static let perDegree = 1250.0
    /// Near a pole a cell has nearly no width.
    private static let widestMargin = 64 / perDegree
    /// Between the numbers of 2 rows. Odd, so that the rows do not fall on 1 another in a table.
    private static let rowStride = 40_503

    @inline(__always)
    static func row(_ lat: Double) -> Int { Int((lat * perDegree).rounded(.down)) }

    @inline(__always)
    static func column(_ lon: Double) -> Int { Int((lon * perDegree).rounded(.down)) }

    /// A number for a table, not the only cell with it.
    @inline(__always)
    static func home(_ row: Int, _ column: Int) -> Int { row &* rowStride &+ column }

    /// So many metres in degrees of latitude and longitude.
    static func margin(_ metres: Double, at lat: Double) -> SIMD2<Double> {
        let lon = metres / GroundMetres.perLonDegree(at: lat)
        return SIMD2(metres / GroundMetres.perDegree, lon >= 0 && lon < widestMargin ? lon : widestMargin)
    }

    /// The cells that a segment passes, by row and column. Counted by hand: a range is slower here.
    @inline(__always)
    static func each(of segment: GroundSegment, in rows: ClosedRange<Int>, _ body: (Int, Int) -> Void) {
        let first = row(segment.south), last = row(segment.north), isLong = last - first > 1
        var row = max(first, rows.lowerBound)
        while row <= min(last, rows.upperBound) {
            var (west, east) = (segment.west, segment.east)
            if isLong {
                // The part of it in this row.
                (west, east) = segment.longitudes(from: Double(row) / perDegree, to: Double(row + 1) / perDegree)
            }
            var column = column(west)
            let lastColumn = Self.column(east)
            while column <= lastColumn {
                body(row, column)
                column += 1
            }
            row += 1
        }
    }
}
