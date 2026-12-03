import Foundation

/// Ground that stands apart from the rest of a map. Its columns are an arc of the circle, so
/// that it can lie across 180 deg.
struct GroundPart {
    /// Ground this many cells apart does not belong together: 0.7 deg, 78 km along a meridian.
    static let gapCells: Int32 = 16

    private static let circle = MapUnits.circle >> MapUnits.gridShift

    private var rows: Range<Int32>
    private var firstColumn: Int32
    private var columns: Int32

    private init(_ box: GridRect) {
        rows = box.span(along: .lat)
        firstColumn = box.minLon
        columns = Int32(box.columns)
    }

    /// Boxes that are near each other make 1 part, and so do parts.
    static func parts(of boxes: [GridRect]) -> [GroundPart] {
        var parts: [GroundPart] = []
        for box in boxes where !box.isEmpty {
            var part = GroundPart(box)
            // Grown, it can come near one it was not near before.
            while let near = parts.firstIndex(where: part.isNear) { part.join(parts.remove(at: near)) }
            parts.append(part)
        }
        return parts
    }

    func contains(lat: Int32, lon: Int32) -> Bool {
        rows.contains(lat) && Self.eastwards(from: firstColumn, to: lon) < columns
    }

    private func isNear(_ other: GroundPart) -> Bool {
        let apart = max(rows.lowerBound - other.rows.upperBound, other.rows.lowerBound - rows.upperBound)
        guard apart < Self.gapCells else { return false }
        return reaches(other) || other.reaches(self)
    }

    /// Whether `other` starts within this part or a little east of it.
    private func reaches(_ other: GroundPart) -> Bool {
        Self.eastwards(from: firstColumn, to: other.firstColumn) < columns + Self.gapCells
    }

    private mutating func join(_ other: GroundPart) {
        rows = min(rows.lowerBound, other.rows.lowerBound)..<max(rows.upperBound, other.rows.upperBound)
        // The shorter of the 2 arcs that hold both.
        let here = max(columns, Self.eastwards(from: firstColumn, to: other.firstColumn) + other.columns)
        let there = max(other.columns, Self.eastwards(from: other.firstColumn, to: firstColumn) + columns)
        if there < here { firstColumn = other.firstColumn }
        columns = min(here, there)
    }

    private static func eastwards(from: Int32, to: Int32) -> Int32 {
        let steps = (to - from) % circle
        return steps < 0 ? steps + circle : steps
    }
}
