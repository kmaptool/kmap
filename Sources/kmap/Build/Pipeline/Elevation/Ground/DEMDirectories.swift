import Foundation

enum DEMDirectories {
    /// Finest first, each burned copy ahead of its original.
    static func ranked(chosen: [String], burned burnedDirectories: [URL] = []) -> [URL] {
        // A fetch may be unpacking, its tiles cut short.
        let directories = Set(
            FileTools.filesThroughLinks(under: Paths.hgtCache, extension: "hgt").map { $0.deletingLastPathComponent() }
                .filter { !$0.pathComponents.contains(where: ViewfinderDEM.isStaging) }
        )
        // The cache holds sources this map did not ask for. The chosen rank first, or the DEM
        // disagrees with the contours.
        let unread = uncredited(chosen: chosen).union(DEMSources.unfilledFolders.map { $0.lowercased() })
        func rank(_ url: URL) -> Int {
            let name = url.lastPathComponent.lowercased()
            for source in DEMSources.all
            where name == source.directoryName.lowercased() {
                if let index = chosen.firstIndex(of: source.sourceID) { return index }
            }
            if let index = chosen.firstIndex(of: name) { return index }
            // The others still fill holes, those of like resolution first.
            let wantsOneArc = chosen.first.map { $0.contains("1") } ?? true
            return name.contains("1") == wantsOneArc ? 100 : 200
        }
        let cached = directories.filter { !unread.contains($0.lastPathComponent.lowercased()) }
            .sorted { a, b in
                let ra = rank(a), rb = rank(b)
                return ra == rb ? a.path < b.path : ra < rb
            }
        // It never outranks a finer source.
        return cached.flatMap { dir -> [URL] in
            let burned = burnedDirectories.first {
                $0.lastPathComponent == dir.lastPathComponent
            }
            return [burned, dir].compactMap { $0 }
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
        let name = directory.lowercased()
        return DEMSources.all.first { $0.directoryName.lowercased() == name }?.sourceID ?? name
    }

    static func isOneArcSecond(_ directory: URL) -> Bool {
        let name = directory.lastPathComponent.lowercased()
        return name == ViewfinderDEM.directoryName(1).lowercased()
            || DEMSources.all.contains { $0.nodes == 3601 && name == $0.directoryName.lowercased() }
    }
}
