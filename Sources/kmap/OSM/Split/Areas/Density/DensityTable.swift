import Foundation

/// How many nodes any rectangle of cells holds.
struct DensityTable {
    let total: Int
    let occupied: GridRect

    /// Running totals, with a row and a column of zeroes ahead.
    private let sums: [Int64]
    private let stride: Int

    /// Only the nodes in `part`, or all of them.
    init(_ density: NodeDensity, in part: GroundPart? = nil) {
        func forEachCell(_ body: (_ lat: Int32, _ lon: Int32, _ nodes: Int32) -> Void) {
            density.forEachCell { lat, lon, nodes in
                if part?.contains(lat: lat, lon: lon) ?? true { body(lat, lon, nodes) }
            }
        }
        var total = 0, box = GridRect.nothing
        forEachCell { lat, lon, nodes in
            total += Int(nodes)
            box.extend(by: GridRect(minLat: lat, minLon: lon, maxLat: lat + 1, maxLon: lon + 1))
        }
        if total == 0 { box = GridRect(minLat: 0, minLon: 0, maxLat: 0, maxLon: 0) }

        let stride = box.columns + 1
        var sums = [Int64](repeating: 0, count: (box.rows + 1) * stride)
        forEachCell { lat, lon, nodes in
            sums[(Int(lat - box.minLat) + 1) * stride + Int(lon - box.minLon) + 1] = Int64(nodes)
        }
        for row in 0..<box.rows {
            for at in (row + 1) * stride + 1..<(row + 2) * stride {
                sums[at] += sums[at - stride] + sums[at - 1] - sums[at - stride - 1]
            }
        }
        self.total = total
        occupied = box
        self.sums = sums
        self.stride = stride
    }

    func count(_ rect: GridRect) -> Int {
        let rows = occupied.span(along: .lat), columns = occupied.span(along: .lon)
        let lats = rect.span(along: .lat).clamped(to: rows), lons = rect.span(along: .lon).clamped(to: columns)
        guard !lats.isEmpty, !lons.isEmpty else { return 0 }
        let top = Int(lats.lowerBound - rows.lowerBound) * stride
        let bottom = Int(lats.upperBound - rows.lowerBound) * stride
        let left = Int(lons.lowerBound - columns.lowerBound), right = Int(lons.upperBound - columns.lowerBound)
        return Int(sums[bottom + right] - sums[top + right] - sums[bottom + left] + sums[top + left])
    }

    func count(line: Int32, across axis: GridAxis, in rect: GridRect) -> Int {
        count(rect.narrowed(to: line..<line + 1, along: axis))
    }

    /// The first of equals; empty where every line holds a node.
    func widestGap(in rect: GridRect, along axis: GridAxis) -> Range<Int32> {
        var widest: Range<Int32> = 0..<0
        var start: Int32?
        for line in rect.span(along: axis) {
            guard count(line: line, across: axis, in: rect) == 0 else {
                start = nil
                continue
            }
            let from = start ?? line
            start = from
            if Int(line - from) + 1 > widest.count { widest = from..<line + 1 }
        }
        return widest
    }
}
