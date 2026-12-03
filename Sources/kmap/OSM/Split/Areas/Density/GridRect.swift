import Foundation

/// In cells of the alignment grid, half-open.
struct GridRect: Equatable {
    static let nothing = GridRect(minLat: .max, minLon: .max, maxLat: .min, maxLon: .min)

    var minLat: Int32
    var minLon: Int32
    var maxLat: Int32
    var maxLon: Int32

    init(minLat: Int32, minLon: Int32, maxLat: Int32, maxLon: Int32) {
        self.minLat = minLat
        self.minLon = minLon
        self.maxLat = maxLat
        self.maxLon = maxLon
    }

    /// Rounded out to whole cells.
    init(covering area: TileArea) {
        minLat = area.minLat >> MapUnits.gridShift
        minLon = area.minLon >> MapUnits.gridShift
        maxLat = (area.maxLat + MapUnits.gridMask) >> MapUnits.gridShift
        maxLon = (area.maxLon + MapUnits.gridMask) >> MapUnits.gridShift
    }

    var rows: Int { max(0, Int(maxLat) - Int(minLat)) }
    var columns: Int { max(0, Int(maxLon) - Int(minLon)) }
    var isEmpty: Bool { rows == 0 || columns == 0 }

    var area: TileArea {
        TileArea(
            minLat: minLat << MapUnits.gridShift,
            minLon: minLon << MapUnits.gridShift,
            maxLat: maxLat << MapUnits.gridShift,
            maxLon: maxLon << MapUnits.gridShift
        )
    }

    var longerAxis: GridAxis { rows >= columns ? .lat : .lon }

    func contains(lat: Int32, lon: Int32) -> Bool {
        lat >= minLat && lat < maxLat && lon >= minLon && lon < maxLon
    }

    func span(along axis: GridAxis) -> Range<Int32> {
        axis == .lat ? minLat..<maxLat : minLon..<maxLon
    }

    func narrowed(to span: Range<Int32>, along axis: GridAxis) -> GridRect {
        var out = self
        switch axis {
        case .lat: (out.minLat, out.maxLat) = (span.lowerBound, span.upperBound)
        case .lon: (out.minLon, out.maxLon) = (span.lowerBound, span.upperBound)
        }
        return out
    }

    func cut(at line: Int32, along axis: GridAxis) -> (lower: GridRect, upper: GridRect) {
        let span = span(along: axis)
        return (
            narrowed(to: span.lowerBound..<line, along: axis), narrowed(to: line..<span.upperBound, along: axis)
        )
    }

    mutating func extend(by other: GridRect) {
        minLat = min(minLat, other.minLat)
        minLon = min(minLon, other.minLon)
        maxLat = max(maxLat, other.maxLat)
        maxLon = max(maxLon, other.maxLon)
    }
}
