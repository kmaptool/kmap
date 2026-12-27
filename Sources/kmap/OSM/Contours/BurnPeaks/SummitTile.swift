import Foundation

/// A .hgt tile whose cells are raised.
struct SummitTile {
    /// May be past the edges.
    typealias Window = (rows: ClosedRange<Int>, columns: ClosedRange<Int>)

    /// Samples a side.
    let n: Int
    let degree: DegreeCell
    /// As in the file, big-endian.
    private(set) var samples: [UInt8]
    private(set) var isChanged = false
    /// The cells raised since it was read, each once.
    private(set) var raised = 0
    /// Before any was raised: what 0 is the sea does not depend on the summits.
    private let measured: [UInt8]

    /// - Parameter copy: the tile with some of its cells raised.
    init(_ path: URL, of degree: DegreeCell, raisedIn copy: URL? = nil) throws {
        measured = [UInt8](try Data(contentsOf: path))
        samples = try copy.map { [UInt8](try Data(contentsOf: $0)) } ?? measured
        n = Int(Double(measured.count / 2).squareRoot().rounded())
        guard n >= 2, n * n * 2 == measured.count, samples.count == measured.count else {
            throw SummitTileTrouble.notSquare(path.lastPathComponent, measured.count)
        }
        self.degree = degree
    }

    /// The nearest cell, the north row first. Past the edges for a place on a neighbour.
    func cell(at latitude: Double, _ longitude: Double) -> (row: Int, column: Int) {
        // 179.9 E is just west of W180.
        let east = MapUnits.nearSide(longitude - Double(degree.lon), of: 0)
        return (
            Int(((Double(degree.lat) + 1 - latitude) * Double(n - 1)).rounded()),
            Int((east * Double(n - 1)).rounded())
        )
    }

    func height(_ row: Int, _ column: Int) -> Int { height(row, column, in: samples) }

    /// The cells that `radius` metres are at a latitude, a tile at most.
    func reach(of radius: Double, at latitude: Double) -> (rows: Int, columns: Int) {
        let step = GroundMetres.perDegree / Double(n - 1)
        func cells(_ step: Double) -> Int { max(1, Int(min(radius / step, Double(n)).rounded(.up))) }
        return (cells(step), cells(step * cos(latitude * .pi / 180)))
    }

    func window(
        around cell: (row: Int, column: Int),
        rows: Int,
        columns: Int
    ) -> Window {
        (cell.row - rows...cell.row + rows, cell.column - columns...cell.column + columns)
    }

    /// The same ground on a tile of another grid is from the nearest sample to the nearest.
    func window(of square: SummitSquare) -> Window {
        let first = cell(at: square.north, square.west), last = cell(at: square.south, square.east)
        return (first.row...last.row, first.column...last.column)
    }

    func square(of window: Window) -> SummitSquare {
        let north = Double(degree.lat) + 1, west = Double(degree.lon), step = 1 / Double(n - 1)
        return SummitSquare(
            south: north - Double(window.rows.upperBound) * step,
            west: west + Double(window.columns.lowerBound) * step,
            north: north - Double(window.rows.lowerBound) * step,
            east: west + Double(window.columns.upperBound) * step
        )
    }

    /// From the lowest ground of this tile in a window to the highest. 0 is the sea or nothing.
    func ground(in window: Window) -> ClosedRange<Int>? {
        var ground: ClosedRange<Int>?
        forEach(in: window) { row, column in
            let height = height(row, column)
            guard Self.isGround(height) else { return }
            ground = min(ground?.lowerBound ?? height, height)...max(ground?.upperBound ?? height, height)
        }
        return ground
    }

    /// Raises the cells of a window to at least `value`, and returns how many changed. A void
    /// stays, and 0, which is the sea or nothing. Land below the sea is raised as any.
    @discardableResult
    mutating func raise(_ window: Window, to value: Int) -> Int {
        var lifted: [(Int, Int)] = []
        forEach(in: window) { row, column in
            let ground = height(row, column, in: measured)
            if Self.isGround(ground), height(row, column) < value {
                lifted.append((row, column))
                if height(row, column) == ground { raised += 1 }
            }
        }
        for (row, column) in lifted { set(row, column, value) }
        return lifted.count
    }

    /// The degrees beside this one that a window reaches. 2 tiles have their edge row in common.
    func neighbours(of window: Window) -> [DegreeCell] {
        let last = n - 1, (rows, columns) = window
        let norths = [rows.lowerBound <= 0 ? 1 : nil, 0, rows.upperBound >= last ? -1 : nil].compactMap { $0 }
        let easts = [columns.lowerBound <= 0 ? -1 : nil, 0, columns.upperBound >= last ? 1 : nil].compactMap { $0 }
        return norths.flatMap { north in
            easts.filter { north != 0 || $0 != 0 }.map { degree.offset(north: north, east: $0) }
        }
    }

    private static func isGround(_ height: Int) -> Bool { height > HGTVoid.highest && height != 0 }

    /// The cells of a window that this tile has.
    private func forEach(in window: Window, _ body: (Int, Int) -> Void) {
        let tile = 0...n - 1
        guard window.rows.overlaps(tile), window.columns.overlaps(tile) else { return }
        for row in window.rows.clamped(to: tile) {
            for column in window.columns.clamped(to: tile) { body(row, column) }
        }
    }

    private func height(_ row: Int, _ column: Int, in samples: [UInt8]) -> Int {
        let at = (row * n + column) * 2
        return Int(Int16(bitPattern: UInt16(samples[at]) << 8 | UInt16(samples[at + 1])))
    }

    private mutating func set(_ row: Int, _ column: Int, _ value: Int) {
        let at = (row * n + column) * 2
        let bits = UInt16(bitPattern: Int16(clamping: value))
        samples[at] = UInt8(bits >> 8)
        samples[at + 1] = UInt8(bits & 0xFF)
        isChanged = true
    }
}
