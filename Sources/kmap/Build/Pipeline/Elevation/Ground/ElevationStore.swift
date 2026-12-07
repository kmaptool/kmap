import Foundation

final class ElevationStore: Sendable {
    let sources: ElevationSources
    let ground: ElevationGround
    private let state = Locked(ElevationStoreState())

    init(sources: ElevationSources, ground: ElevationGround) {
        self.sources = sources
        self.ground = ground
    }

    var isOneArcSecond: Bool {
        let fine = serving().map { DEMDirectories.isOneArcSecond($0.folder) }
        let count = fine.filter { $0 }.count
        return count > 0 && count * 2 >= fine.count
    }

    /// Finest first.
    func searchPaths() -> [URL] {
        if let kept = state.withLock({ $0.paths }) { return kept }
        let ranked = walk()
        state.withLock { $0.paths = ranked }
        return ranked
    }

    func forget() { state.withLock { $0.paths = nil } }

    func burned(_ folders: [URL]) {
        state.withLock {
            $0.burned = folders
            $0.paths = nil
        }
    }

    /// The cells of this map on disk; the cache may hold others'.
    func count() -> Int {
        let folders = walk()
        return ground.cells.filter { Self.folder(of: $0, in: folders) != nil }.count
    }

    func folder(of cell: (lat: Int, lon: Int)) -> URL? { Self.folder(of: cell, in: searchPaths()) }

    /// Best first. A burned copy counts as its original.
    func sourcesUsed() -> [String] {
        let used = Set(serving().map(\.folder))
        var ids: [String] = []
        for folder in searchPaths() where used.contains(folder) {
            let id = DEMDirectories.sourceID(of: folder.lastPathComponent)
            if !ids.contains(id) { ids.append(id) }
        }
        return ids
    }

    private func serving() -> [(cell: (lat: Int, lon: Int), folder: URL)] {
        let folders = searchPaths()
        return ground.cells.compactMap { cell in Self.folder(of: cell, in: folders).map { (cell, $0) } }
    }

    private func walk() -> [URL] {
        DEMDirectories.ranked(chosen: sources.ids, burned: state.withLock { $0.burned })
    }

    private static func folder(of cell: (lat: Int, lon: Int), in folders: [URL]) -> URL? {
        let name = HGTName.of(lat: cell.lat, lon: cell.lon) + ".hgt"
        return folders.first { FileTools.exists($0.appendingPathComponent(name)) }
    }
}
