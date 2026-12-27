import Foundation

/// The rasters of many cells, opened on demand and kept. `lock` guards all that changes.
final class ElevationMosaic: @unchecked Sendable {
    /// The cells whose rasters have the nodes of 1 cell: its own first. The south row, the east
    /// column and their corner are of the neighbours.
    private static let sources = [
        (0, 0), (-1, 0), (0, 1), (-1, 1),
        (0, -1), (-1, -1), (1, 0), (1, 1), (1, -1)
    ]

    private let locate: (DegreeCell) -> URL?
    private let lock = NSLock()
    private var open: [DegreeCell: MosaicTile] = [:]
    private var absent: Set<DegreeCell> = []
    private var failures: [DegreeCell: Error] = [:]
    private var loans: MosaicLoans

    /// - Parameters:
    ///   - converting: the cells to be converted. The others only lend their edges.
    ///   - locate: the file of a cell, nil for open sea.
    init(converting: [DegreeCell]? = nil, locate: @escaping (DegreeCell) -> URL?) {
        loans = MosaicLoans(converting: converting.map(Set.init))
        self.locate = locate
    }

    static func sources(of cell: DegreeCell) -> [DegreeCell] {
        sources.map { cell.offset(north: $0.0, east: $0.1) }
    }

    func tile(_ cell: DegreeCell) -> MosaicTile? {
        lock.lock()
        defer { lock.unlock() }
        if let kept = open[cell] { return kept }
        if absent.contains(cell) { return nil }
        guard let url = locate(cell) else {
            absent.insert(cell)
            return nil
        }
        do {
            let tile = try MosaicTile(try GeoTIFF(contentsOf: url), of: cell)
            open[cell] = tile
            return tile
        } catch {
            absent.insert(cell)
            failures[cell] = error
            return nil
        }
    }

    /// What `body` finds in the raster of a cell. One that does not decode is dropped: the cell has
    /// no raster from then on.
    func read<Found>(_ cell: DegreeCell, _ body: (MosaicTile) throws -> Found?) -> Found? {
        guard let tile = tile(cell) else { return nil }
        do {
            return try body(tile)
        } catch {
            lock.lock()
            defer { lock.unlock() }
            open[cell] = nil
            absent.insert(cell)
            failures[cell] = error
            return nil
        }
    }

    /// Why the file of the cell did not open or decode.
    func failure(_ cell: DegreeCell) -> Error? {
        lock.lock()
        defer { lock.unlock() }
        return failures[cell]
    }

    /// Drops the decoded tiles of a converted cell, and of each neighbour with no use left. A
    /// neighbour still to be converted decodes the shared edge again, which is cheaper than a whole
    /// region in memory.
    func release(_ cell: DegreeCell) {
        lock.lock()
        let done = loans.release(cell) { borrower in
            !absent.contains(borrower) && (open[borrower] != nil || locate(borrower) != nil)
        }
        let tiles = done.compactMap { open[$0] }
        lock.unlock()
        for tile in tiles { tile.raster.dropDecoded() }
    }
}
