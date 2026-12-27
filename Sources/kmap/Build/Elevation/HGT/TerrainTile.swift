import Foundation

struct TerrainTile {
    let cell: DegreeCell
    let grid: HGTGrid
    private let data: Data

    /// Nil where the file is not of a known size.
    init?(_ cell: DegreeCell, in directory: URL) {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent(cell.tileName), options: .alwaysMapped),
            let grid = HGTGrid(bytes: data.count)
        else { return nil }
        self.cell = cell
        self.data = data
        self.grid = grid
    }

    /// Between the 4 samples around the place. Nil where one of them is a void.
    func height(_ lat: Double, _ lon: Double) -> Double? {
        let last = grid.side - 1
        let y = max(0, min(Double(last), (Double(cell.lat) + 1 - lat) * Double(last)))
        // 180 E is the west edge of W180 and the east one of E179.
        let east = MapUnits.nearSide(lon - Double(cell.lon), of: 0)
        let x = max(0, min(Double(last), east * Double(last)))
        let row = min(last - 1, Int(y)), column = min(last - 1, Int(x))
        let down = y - Double(row), across = x - Double(column)
        var sum = 0.0
        // A sample without weight may be missing.
        for (row, column, weight) in [
            (row, column, (1 - across) * (1 - down)), (row, column + 1, across * (1 - down)),
            (row + 1, column, (1 - across) * down), (row + 1, column + 1, across * down)
        ] where weight > 0 {
            guard let height = sample(row, column) else { return nil }
            sum += height * weight
        }
        return sum
    }

    private func sample(_ row: Int, _ column: Int) -> Double? {
        let at = (row * grid.side + column) * 2
        let raw = Int16(bitPattern: UInt16(data[at]) << 8 | UInt16(data[at + 1]))
        return raw <= HGTVoid.highest ? nil : Double(raw)
    }
}
