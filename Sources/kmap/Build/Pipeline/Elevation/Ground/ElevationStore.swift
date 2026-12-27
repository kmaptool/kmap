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
        let fine = serving().map(DEMDirectories.isOneArcSecond)
        let count = fine.filter { $0 }.count
        return count > 0 && count * 2 >= fine.count
    }

    /// Best first.
    func searchPaths() -> [URL] {
        if let kept = state.withLock({ $0.paths }) { return kept }
        let ranked = walk()
        state.withLock { $0.paths = ranked }
        return ranked
    }

    func forget() { state.withLock { $0.paths = nil } }

    /// - Parameter copies: the folder of each.
    func burned(_ copies: [DegreeCell: URL]) { state.withLock { $0.burned = copies } }

    /// The cells of this map on disk; the cache may hold others'.
    func count() -> Int {
        let folders = walk()
        return ground.cells.filter { Self.folder(of: $0, in: folders) != nil }.count
    }

    /// That of its burned copy, or of the first source that has it.
    func folder(of cell: DegreeCell) -> URL? {
        state.withLock { $0.burned[cell] } ?? Self.folder(of: cell, in: searchPaths())
    }

    /// Best first. A burned copy counts as its original.
    func sourcesUsed() -> [String] {
        func ids(_ folders: [URL]) -> [String] { folders.map { DEMDirectories.sourceID(of: $0.lastPathComponent) } }
        let used = Set(ids(serving()))
        return ids(searchPaths()).reduce(into: []) { if used.contains($1), !$0.contains($1) { $0.append($1) } }
    }

    /// The folder of each cell on disk.
    private func serving() -> [URL] { ground.cells.compactMap(folder) }

    private func walk() -> [URL] { DEMDirectories.ranked(chosen: sources.ids) }

    private static func folder(of cell: DegreeCell, in folders: [URL]) -> URL? {
        folders.first { DEMDirectories.holds(cell, in: $0) }
    }
}
