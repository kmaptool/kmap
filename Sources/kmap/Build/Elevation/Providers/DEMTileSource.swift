import Foundation

/// A source published as a GeoTIFF a cell, with a list of the cells it has.
protocol DEMTileSource: DEMSource {
    /// The folder of the downloads not yet converted.
    var tifCacheName: String { get }
    /// The survey, for the progress line.
    var family: String { get }
    var longitudeSteps: LongitudeSteps { get }
    var tileListURL: URL? { get }
    var tileListCacheName: String { get }
    func tileURL(_ cell: DegreeCell) -> URL?
    func parseTileList(_ text: String) -> Set<DegreeCell>
    /// Whether the list came to its end. A connection may close in the middle without an error.
    func isWholeTileList(_ data: Data) -> Bool
}

extension DEMTileSource {
    var kind: DEMSourceKind { .tiled(self) }

    var tifCacheDirectory: URL {
        Paths.cache.appendingPathComponent(tifCacheName, isDirectory: true)
    }

    var seams: HGTSeams { HGTSeams(directory: cacheDirectory, grid: grid, steps: longitudeSteps) }

    /// Whether the error means that the source has no such tile. A refusal does not.
    func isAbsent(_ error: Error) -> Bool {
        if case DownloadError.badStatus(404, _) = error { return true }
        return false
    }

    /// Here only when complete, and until its .hgt is made.
    func downloadedTif(_ cell: DegreeCell) -> URL {
        tifCacheDirectory.appendingPathComponent("\(cell.name).tif")
    }
}
