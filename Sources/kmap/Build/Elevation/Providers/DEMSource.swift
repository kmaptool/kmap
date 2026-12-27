import Foundation

/// An elevation source, kept as .hgt tiles in a folder of its own.
protocol DEMSource: Sendable {
    /// As settings, flags and the build screen have it.
    var sourceID: String { get }
    /// Under hgt/. mkgmap and the choice of dem-dists read the resolution from the digit in it.
    var directoryName: String { get }
    var grid: HGTGrid { get }
    var kind: DEMSourceKind { get }
    /// As the build log has it.
    var label: String { get }
    /// The lines required by the licence on the map.
    var credits: [String] { get }
    /// Whether the cell is known to have only sea.
    func isSea(_ cell: DegreeCell) -> Bool
}

extension DEMSource {
    var credits: [String] { [] }

    var cacheDirectory: URL {
        Paths.hgtCache.appendingPathComponent(directoryName, isDirectory: true)
    }

    /// Whether the cell is in the cache, whole.
    func has(_ cell: DegreeCell) -> Bool { grid.isWhole(cachedTile(cell)) }

    func isSea(_ cell: DegreeCell) -> Bool { false }

    func cachedTile(_ cell: DegreeCell) -> URL {
        cacheDirectory.appendingPathComponent(cell.tileName)
    }
}
