import Foundation

/// The ground under the roads, from .hgt tiles.
final class Terrain {
    /// 1 arc-second along a meridian, in metres.
    private static let metresPerArcSecond = 30.9

    /// A tile is read from the first one that has it.
    private let directories: [URL]
    private var tiles: [DegreeCell: TerrainTile?] = [:]

    init(directories: [URL]) {
        self.directories = directories
    }

    convenience init(directory: URL) {
        self.init(directories: [directory])
    }

    func elevation(_ lat: Double, _ lon: Double) -> Double? {
        reading(lat, lon)?.height
    }

    /// The steepest gradient in degrees, over 1 step of the tile's grid.
    func slope(_ lat: Double, _ lon: Double) -> Double? {
        guard let (here, grid) = reading(lat, lon) else { return nil }
        let step = 1.0 / Double(grid.side - 1)
        let span = Self.metresPerArcSecond * Double(grid.step)
        let east = span * cos(lat * .pi / 180)
        var worst = 0.0
        for (dlat, dlon, run) in [
            (step, 0.0, span), (-step, 0.0, span),
            (0.0, step, east), (0.0, -step, east)
        ] {
            if let other = elevation(lat + dlat, lon + dlon), run > 0 {
                worst = max(worst, abs(other - here) / run)
            }
        }
        return atan(worst) * 180 / .pi
    }

    /// A place on a degree line is in 2 tiles. The north and the east one are tried first.
    private func reading(_ lat: Double, _ lon: Double) -> (height: Double, grid: HGTGrid)? {
        let cell = DegreeCell(holding: lat, lon)
        for north in lat == Double(cell.lat) ? [0, -1] : [0] {
            for east in lon == lon.rounded() ? [0, -1] : [0] {
                guard let tile = tile(cell.offset(north: north, east: east)),
                    let height = tile.height(lat, lon)
                else { continue }
                return (height, tile.grid)
            }
        }
        return nil
    }

    private func tile(_ cell: DegreeCell) -> TerrainTile? {
        if let kept = tiles[cell] { return kept }
        let found = directories.firstResult { TerrainTile(cell, in: $0) }
        tiles.updateValue(found, forKey: cell)
        return found
    }
}
