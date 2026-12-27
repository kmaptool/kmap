import Foundation

/// The ground of regions as cells, so that a point is looked up and not cast against every edge.
/// Grown a little: extracts are cut past the outline, and a contour should reach the edge of the
/// data.
struct GroundMask: ContourGround {
    /// Degrees past the outline.
    static let margin = 0.05

    /// Degrees of a cell, about 550 m: a country is a few megabytes.
    private static let preferredCell = 0.005
    /// A larger ground has larger cells.
    private static let mostCells = 16_000_000

    let cell: Double
    private var cells: [Bool]
    private let columns: Int, rows: Int
    private let minLon: Double, minLat: Double

    /// Nil without ground. A hole of a region does not clear the ground of another, as Lesotho in
    /// South Africa.
    init?(of regions: [RegionOutline]) {
        let ground = regions.flatMap(\.grounds).reduce(into: BBox.empty) { box, ring in
            for point in ring.points { box.extend(lon: point.lon, lat: point.lat) }
        }
        guard ground.minLon < ground.maxLon, ground.minLat < ground.maxLat else { return nil }
        minLon = ground.minLon - Self.margin
        minLat = ground.minLat - Self.margin
        let width = ground.maxLon + Self.margin - minLon, height = ground.maxLat + Self.margin - minLat
        var side = Self.preferredCell
        while (width / side) * (height / side) > Double(Self.mostCells) { side *= 2 }
        cell = side
        columns = max(1, Int((width / side).rounded(.up)))
        rows = max(1, Int((height / side).rounded(.up)))
        cells = [Bool](repeating: false, count: columns * rows)
        for region in regions { add(region) }
        grow(by: max(1, Int((Self.margin / side).rounded())))
    }

    func keeps(lat: Double, lon: Double) -> Bool {
        let column = Int(((lon - minLon) / cell).rounded(.down))
        let row = Int(((lat - minLat) / cell).rounded(.down))
        guard column >= 0, column < columns, row >= 0, row < rows else { return false }
        return cells[row * columns + column]
    }

    /// The lines cut to the ground.
    func clip(_ lines: [ContourLine]) -> [ContourLine] { ContourClip(ground: self).clip(lines) }

    /// Fills the rings of a region, then clears its holes, whatever their order in the file.
    private mutating func add(_ region: RegionOutline) {
        let holes = region.rings.filter(\.isHole)
        guard !holes.isEmpty else {
            for ring in region.grounds { fill(ring, in: &cells, with: true) }
            return
        }
        // On a layer of its own, joined after.
        var layer = [Bool](repeating: false, count: cells.count)
        for ring in region.grounds { fill(ring, in: &layer, with: true) }
        for ring in holes { fill(ring, in: &layer, with: false) }
        for i in layer.indices where layer[i] { cells[i] = true }
    }

    /// By scanlines through the centres of the rows, even-odd.
    private func fill(_ ring: OutlineRing, in cells: inout [Bool], with value: Bool) {
        guard ring.points.count >= OutlineRing.fewestPoints else { return }
        let points = ring.points, box = ring.box
        let first = max(0, Int(((box.minLat - minLat) / cell).rounded(.down)) - 1)
        let last = min(rows - 1, Int(((box.maxLat - minLat) / cell).rounded(.up)) + 1)
        guard first <= last else { return }
        for row in first...last {
            let lat = minLat + (Double(row) + 0.5) * cell
            var crossings: [Double] = []
            var j = points.count - 1
            for i in 0..<points.count {
                let a = points[j], b = points[i]
                j = i
                if (a.lat > lat) == (b.lat > lat) { continue }
                crossings.append(a.lon + (b.lon - a.lon) * (lat - a.lat) / (b.lat - a.lat))
            }
            crossings.sort()
            for k in stride(from: 0, to: crossings.count - 1, by: 2) {
                let from = max(0, Int(((crossings[k] - minLon) / cell).rounded(.down)))
                let to = min(columns - 1, Int(((crossings[k + 1] - minLon) / cell).rounded(.up)))
                if from <= to { for column in from...to { cells[row * columns + column] = value } }
            }
        }
    }

    /// Along each row, and then each column.
    private mutating func grow(by reach: Int) {
        var wide = cells
        for row in 0..<rows {
            let base = row * columns
            for column in 0..<columns where cells[base + column] {
                for d in max(0, column - reach)...min(columns - 1, column + reach) { wide[base + d] = true }
            }
        }
        cells = wide
        for column in 0..<columns {
            for row in 0..<rows where wide[row * columns + column] {
                for d in max(0, row - reach)...min(rows - 1, row + reach) { cells[d * columns + column] = true }
            }
        }
    }
}
