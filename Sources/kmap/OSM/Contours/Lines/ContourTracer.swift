import CVector
import Foundation

/// Traces contour lines across a .hgt tile by marching squares.
struct ContourTracer {
    /// About a millimetre of ground, less than a device draws.
    static let defaultFlatness = 1e-8

    /// From a height to its place in a table of every height.
    private static let offset = -Int(Int16.min)
    /// Of a void. No height has it.
    private static let noBand = Int32.max

    let grid: ContourGrid
    /// Metres between lines.
    let step: Int
    /// False keeps every crossing, to compare with another tracer.
    var tidy = true
    /// Degrees off the line between its neighbours within which a point is dropped. Of a run of
    /// dropped points the last may be further off.
    var flatness = Self.defaultFlatness
    /// Cells past it are not traced: a tile is a whole degree, a region is not.
    var clip: BBox?

    /// Every contour of the tile, at each multiple of `step` that the ground reaches. 1 sweep
    /// serves all the levels: the corners of a cell decide which may cross it.
    func trace() -> [ContourLine] {
        let bounds = bounds()
        guard step > 0, let heights = ContourTiming.measure("range", { heights(in: bounds) }) else { return [] }
        let base = Int((Double(heights.lowerBound) / Double(step)).rounded(.down)) * step
        let levels = Array(stride(from: base, through: heights.upperBound, by: step))
        var sweep = levels.map { _ in ContourLevel(width: grid.n) }
        ContourTiming.measure("collect") {
            collect(into: &sweep, base: base, bounds: bounds)
        }
        let stitch = ContourStitch(grid: grid, tidy: tidy, flatness: flatness)
        return ContourTiming.measure("assemble") {
            levels.indices.flatMap { index in
                // Taken out, so that its memory is freed with the level.
                var level = ContourLevel(width: 0)
                swap(&level, &sweep[index])
                return stitch.lines(of: level, elevation: levels[index])
            }
        }
    }

    /// The number of points that `trace` makes, before the tidying. The clip counts by its bounds.
    func crossings() -> Int {
        guard step > 0 else { return 0 }
        let (rows, columns) = bounds(), table = Self.bands(base: 0, step: step)
        var here = [Int32](repeating: Self.noBand, count: columns.count), above = here
        var count = 0
        for row in rows {
            bands(of: row, columns, by: table, into: &here)
            count += Self.steps(between: here.dropLast(), and: here.dropFirst())
            // Above the first row there is none.
            count += Self.steps(between: here[...], and: above[...])
            swap(&here, &above)
        }
        return count
    }

    /// The bands of a row, `noBand` for a void.
    private func bands(of row: Int, _ columns: Range<Int>, by table: [Int32], into out: inout [Int32]) {
        grid.samples.withUnsafeBufferPointer { samples in
            for (at, column) in columns.enumerated() {
                let height = Int(samples[row * grid.n + column])
                out[at] = height > HGTVoid.highest ? table[height + Self.offset] : Self.noBand
            }
        }
    }

    /// The levels between the samples of 2 rows, or of 1 row and its next column.
    private static func steps(between one: ArraySlice<Int32>, and other: ArraySlice<Int32>) -> Int {
        one.withUnsafeBufferPointer { one in
            other.withUnsafeBufferPointer { other in
                // Below 2^16 a pair and 2^12 pairs. Without branches, for the vector units.
                var sum: Int32 = 0
                for at in 0..<one.count {
                    let isGround = one[at] != noBand && other[at] != noBand
                    sum &+= isGround ? Int32(truncatingIfNeeded: (one[at] &- other[at]).magnitude) : 0
                }
                return Int(sum)
            }
        }
    }

    /// Nil where there is no ground. The clip counts by its bounds.
    private func heights(in bounds: (rows: Range<Int>, columns: Range<Int>)) -> ClosedRange<Int>? {
        var lowest = Int16.max, highest = Int16.min
        let void = Int16(HGTVoid.highest)
        grid.samples.withUnsafeBufferPointer { samples in
            for row in bounds.rows {
                let start = row * grid.n
                for at in start + bounds.columns.lowerBound..<start + bounds.columns.upperBound {
                    let value = samples[at]
                    lowest = min(lowest, value > void ? value : .max)
                    highest = max(highest, value > void ? value : .min)
                }
            }
        }
        return highest > void ? Int(lowest)...Int(highest) : nil
    }

    private func isOutside(_ row: Int, _ column: Int) -> Bool {
        guard let clip else { return false }
        return !clip.contains(lat: grid.latitude(Double(row)), lon: grid.longitude(Double(column)))
    }

    /// The rows and columns that the clip may reach, 1 more at each edge, as `isOutside` decides.
    private func bounds() -> (rows: Range<Int>, columns: Range<Int>) {
        let whole = 0..<grid.n
        guard let clip else { return (whole, whole) }
        let span = Double(grid.n - 1)
        let top = ((Double(grid.lat) + 1 - clip.maxLat) * span).rounded(.down) - 1
        let bottom = ((Double(grid.lat) + 1 - clip.minLat) * span).rounded(.up) + 1
        let left = ((clip.minLon - Double(grid.lon)) * span).rounded(.down) - 1
        let right = ((clip.maxLon - Double(grid.lon)) * span).rounded(.up) + 1
        func clamp(_ value: Double) -> Int { max(0, min(grid.n - 1, Int(value))) }
        return (clamp(top)..<(clamp(bottom) + 1), clamp(left)..<(clamp(right) + 1))
    }

    /// Puts the crossings of every cell in their levels.
    private func collect(
        into sweep: inout [ContourLevel],
        base: Int,
        bounds: (rows: Range<Int>, columns: Range<Int>)
    ) {
        let n = grid.n
        let clipping = clip != nil
        let up = Self.bands(base: base, step: step), offset = Self.offset

        let rows = bounds.rows.lowerBound..<min(bounds.rows.upperBound, n - 1)
        let columns = bounds.columns.lowerBound..<min(bounds.columns.upperBound, n - 1)
        guard !rows.isEmpty, !columns.isEmpty else { return }
        // The cells of a row whose corners are ground and span a level are found 8 at a time in C:
        // no level crosses most of them. The tests below decide.
        var bandsTop = [Int32](repeating: 0, count: n), bandsBottom = bandsTop
        var marks = [UInt64](repeating: 0, count: (columns.count + 63) / 64)
        func bands(of row: Int, into out: inout [Int32]) {
            grid.samples.withUnsafeBufferPointer { samples in
                out.withUnsafeMutableBufferPointer { out in
                    for column in 0..<n { out[column] = up[Int(samples[row * n + column]) + offset] }
                }
            }
        }
        bands(of: rows.lowerBound, into: &bandsTop)

        for row in rows {
            bands(of: row + 1, into: &bandsBottom)
            grid.samples.withUnsafeBufferPointer { samples in
                bandsTop.withUnsafeBufferPointer { above in
                    bandsBottom.withUnsafeBufferPointer { below in
                        kmap_contour_cells(
                            samples.baseAddress! + row * n + columns.lowerBound,
                            samples.baseAddress! + (row + 1) * n + columns.lowerBound,
                            above.baseAddress! + columns.lowerBound,
                            below.baseAddress! + columns.lowerBound,
                            columns.count,
                            Int16(HGTVoid.highest),
                            &marks
                        )
                    }
                }
            }
            for (at, word) in marks.enumerated() {
                var word = word
                while word != 0 {
                    let column = columns.lowerBound + at * 64 + word.trailingZeroBitCount
                    word &= word - 1
                    let topLeft = grid.value(row, column)
                    let topRight = grid.value(row, column + 1)
                    let bottomLeft = grid.value(row + 1, column)
                    let bottomRight = grid.value(row + 1, column + 1)
                    guard topLeft > HGTVoid.highest, topRight > HGTVoid.highest,
                        bottomLeft > HGTVoid.highest, bottomRight > HGTVoid.highest
                    else { continue }

                    // From the lowest corner to just under the highest.
                    let low = min(min(topLeft, topRight), min(bottomLeft, bottomRight))
                    let high = max(max(topLeft, topRight), max(bottomLeft, bottomRight))
                    guard low < high else { continue }
                    let first = max(0, Int(up[low + offset]))
                    let last = min(sweep.count - 1, Int(up[high + offset]) - 1)
                    guard first <= last else { continue }

                    if clipping,
                        isOutside(row, column) || isOutside(row, column + 1)
                            || isOutside(row + 1, column) || isOutside(row + 1, column + 1)
                    {
                        continue
                    }

                    for index in first...last {
                        cell(
                            row: row,
                            column: column,
                            n: n,
                            level: base + index * step,
                            corners: (topLeft, topRight, bottomLeft, bottomRight),
                            into: &sweep,
                            at: index
                        )
                    }
                }
            }
            swap(&bandsTop, &bandsBottom)
        }
    }

    /// For every height a sample may have, from the lowest, the first level not below it: 2
    /// divisions a cell are slower.
    private static func bands(base: Int, step: Int) -> [Int32] {
        let count = Int(Int16.max) - Int(Int16.min) + 1
        return [Int32](unsafeUninitializedCapacity: count) { table, filled in
            for at in 0..<count { table[at] = Int32(stepsUp(at - offset - base, step)) }
            filled = count
        }
    }

    /// The whole steps to `distance`, rounded up. A division of Swift rounds to 0, and `distance`
    /// may be negative.
    private static func stepsUp(_ distance: Int, _ step: Int) -> Int {
        distance >= 0 ? (distance + step - 1) / step : -((-distance) / step)
    }

    /// Where a level crosses the edges of a cell, and how the crossings are joined.
    private func cell(
        row: Int,
        column: Int,
        n: Int,
        level: Int,
        corners: (Int, Int, Int, Int),
        into sweep: inout [ContourLevel],
        at index: Int
    ) {
        let (topLeft, topRight, bottomLeft, bottomRight) = corners
        let edges = ContourEdges(n: n)

        func cut(_ a: Int, _ b: Int) -> Double? {
            // A corner on the level is not above it. They are common, as both are whole metres.
            guard (a > level) != (b > level) else { return nil }
            return Double(level - a) / Double(b - a)
        }

        var top: Int32?, bottom: Int32?, left: Int32?, right: Int32?
        if let t = cut(topLeft, topRight) {
            top = sweep[index].east(
                row: Int32(row),
                column: column,
                key: edges.key(row, column, south: false),
                at: t
            )
        }
        if let t = cut(bottomLeft, bottomRight) {
            bottom = sweep[index].east(
                row: Int32(row + 1),
                column: column,
                key: edges.key(row + 1, column, south: false),
                at: t
            )
        }
        if let t = cut(topLeft, bottomLeft) {
            left = sweep[index].south(
                row: Int32(row),
                column: column,
                key: edges.key(row, column, south: true),
                at: t
            )
        }
        if let t = cut(topRight, bottomRight) {
            right = sweep[index].south(
                row: Int32(row),
                column: column + 1,
                key: edges.key(row, column + 1, south: true),
                at: t
            )
        }

        // 0, 2 or 4: round the corners, "above the level" changes an even number of times. Not
        // gathered in an array, which is an allocation per cell.
        let crossings = (top == nil ? 0 : 1) + (bottom == nil ? 0 : 1) + (left == nil ? 0 : 1) + (right == nil ? 0 : 1)
        switch crossings {
        case 2:
            if let first = top ?? bottom ?? left, let second = right ?? left ?? bottom {
                sweep[index].join(first, second)
            }
        case 4:
            // A saddle: the 2 arcs cut off 2 opposite corners, by the mean of the cell. Above the
            // level the low corners are cut off, else the high ones, as in contourpy.
            guard let top, let right, let left, let bottom else { break }
            let middle = Double(topLeft + topRight + bottomLeft + bottomRight) / 4
            if (middle > Double(level)) == (topLeft > level) {
                sweep[index].join(top, right); sweep[index].join(left, bottom)
            } else {
                sweep[index].join(top, left); sweep[index].join(right, bottom)
            }
        default:
            break
        }
    }
}
