import Foundation

enum DEMDirectories {
    /// The chosen ones in their order, then those with the grid of the first of them.
    static func ranked(chosen: [String]) -> [URL] {
        // A fetch may be unpacking, its tiles cut short.
        let directories = Set(
            FolderListing.filesThroughLinks(under: Paths.hgtCache, extension: "hgt").map {
                $0.deletingLastPathComponent()
            }
            .filter { !$0.pathComponents.contains(where: ViewfinderStaging.isUnpackFolder) }
        )
        // The cache may have sources not chosen for this map. The chosen ones go first, as for the
        // contours.
        let unread = uncredited(chosen: chosen).union(DEMSources.unfilledFolders.map { $0.lowercased() })
        let first = DEMSources.all.first { $0.sourceID == chosen.first }, grid = first?.grid ?? .oneArcSecond
        func rank(_ url: URL) -> Int {
            let source = source(of: url.lastPathComponent)
            if let index = chosen.firstIndex(where: { $0 == source?.sourceID }) { return index }
            // The others still fill holes.
            return source?.grid == grid ? chosen.count : chosen.count + 1
        }
        return directories.filter { !unread.contains($0.lastPathComponent.lowercased()) }
            .sorted { a, b in
                let ra = rank(a), rb = rank(b)
                return ra == rb ? a.path < b.path : ra < rb
            }
    }

    /// Their credit lines are not on this map. FABDEM's includes Copernicus's.
    static func uncredited(chosen: [String]) -> Set<String> {
        let carried = Set(DEMSources.all.filter { chosen.contains($0.sourceID) }.flatMap(\.credits))
        return Set(
            DEMSources.all.filter { !Set($0.credits).isSubset(of: carried) }
                .map { $0.directoryName.lowercased() }
        )
    }

    static func sourceID(of directory: String) -> String {
        source(of: directory)?.sourceID ?? directory.lowercased()
    }

    /// Whether the folder has the tile of a cell. That of a known source has to be whole.
    static func holds(_ cell: DegreeCell, in folder: URL) -> Bool {
        let tile = folder.appendingPathComponent(cell.tileName)
        return source(of: folder.lastPathComponent)?.grid.isWhole(tile) ?? FileTools.exists(tile)
    }

    static func isOneArcSecond(_ directory: URL) -> Bool {
        source(of: directory.lastPathComponent)?.grid == .oneArcSecond
    }

    /// Nil for a folder of no source.
    private static func source(of directory: String) -> (any DEMSource)? {
        let name = directory.lowercased()
        return DEMSources.all.first { $0.directoryName.lowercased() == name }
    }
}
