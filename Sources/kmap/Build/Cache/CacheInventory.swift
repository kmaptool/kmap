import Foundation

/// The files of kmap in a cache, by name and place.
enum CacheInventory {
    private static let extractNames = Locked([String: (modified: Date?, names: Set<String>)]())

    /// The elevation cache's source folders: each source's, and those no source fills.
    static var sourceFolders: [String] {
        DEMSources.all.map(\.directoryName) + DEMSources.unfilledFolders
    }

    private static var viewfinderFolders: [String] { ViewfinderDEM.allCases.map(\.directoryName) }

    static func contents(_ folder: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    }

    /// The cache, its source folders and the downloads beside it, resolved, each once. One that
    /// leads back to the cache or above it is left.
    static func folders(_ cache: URL, elevation: Bool) -> [(folder: URL, kind: CacheFolderKind, name: String)] {
        let root = FileTools.resolvingLinks(cache)
        guard elevation else { return [(root, .extracts, cache.lastPathComponent)] }
        var out: [(folder: URL, kind: CacheFolderKind, name: String)] = [(root, .elevationTop, cache.lastPathComponent)]
        // Looked up by name: a disk that ignores case finds "cop1" too.
        let beside = cache.deletingLastPathComponent()
        let named =
            sourceFolders.map {
                (
                    cache.appendingPathComponent($0),
                    viewfinderFolders.contains($0) ? CacheFolderKind.viewfinder : .source
                )
            }
            + DEMSources.tiled.map { (beside.appendingPathComponent($0.tifCacheName), CacheFolderKind.tifs) }
            + [(beside.appendingPathComponent(GEDTM30.v12.chunks.directory.lastPathComponent), CacheFolderKind.chunks)]
        for (entry, kind) in named {
            let folder = FileTools.resolvingLinks(entry)
            let holder = folder.path.hasSuffix("/") ? folder.path : folder.path + "/"
            guard FileTools.isDirectory(folder), folder.path != root.path, !root.path.hasPrefix(holder),
                !out.contains(where: { $0.folder.path == folder.path })
            else { continue }
            out.append((folder, kind, entry.lastPathComponent))
        }
        return out
    }

    /// Files, and folders of unpacked archives. A bare extract needs its stamp, or the name of a
    /// region in the index, as a build replaces such a file. `isWanted` is checked before the index
    /// is read.
    static func ownEntries(
        among inside: [URL],
        in folder: URL,
        kind: CacheFolderKind,
        index: URL = Paths.indexCache,
        where isWanted: (URL) -> Bool = { _ in true }
    ) -> [URL] {
        let names = Set(inside.map(\.lastPathComponent))
        return inside.filter { entry in
            let name = entry.lastPathComponent
            guard isWanted(entry), CacheNames.isOwn(name, in: kind) else { return false }
            if kind == .extracts, let extract = CacheNames.extract(ofPlain: name) {
                // The index is long, and not read where there is a stamp.
                guard names.contains(extract + ".stamp") || regionExtractNames(index: index).contains(extract)
                else { return false }
            }
            if kind == .viewfinder && ViewfinderStaging.isOwnName(name) {
                return ViewfinderStaging.isOwn(entry, in: folder)
            }
            return FileTools.isRegularFile(entry)
        }
    }

    /// Whether a part of a download is kmap's, by the same rule.
    static func isOwnPart(_ part: URL, in kind: CacheFolderKind, index: URL = Paths.indexCache) -> Bool {
        guard CacheNames.isOwn(part.deletingPathExtension().lastPathComponent, in: kind) else { return false }
        guard kind == .extracts, let extract = CacheNames.extract(ofPlain: part.lastPathComponent) else { return true }
        return FileTools.exists(part.deletingLastPathComponent().appendingPathComponent(extract + ".stamp"))
            || regionExtractNames(index: index).contains(extract)
    }

    /// Read again only when the index changes.
    static func regionExtractNames(index: URL) -> Set<String> {
        let modified = FileTools.modified(of: index)
        if let held = extractNames.withLock({ $0[index.path] }), held.modified == modified { return held.names }
        let regions = (try? Data(contentsOf: index)).flatMap { try? RegionIndexReader.tree(from: $0).regions } ?? [:]
        let names = Set(regions.keys.map { Paths.cachedExtract(forRegion: $0).lastPathComponent })
        extractNames.withLock { $0[index.path] = (modified, names) }
        return names
    }

    /// Tiles, or extracts, among the entries, and the bytes of all of them.
    static func tally(_ entries: [URL], elevation: Bool) -> (files: Int, bytes: Int64) {
        var files = 0
        var bytes: Int64 = 0
        for entry in entries {
            if FileTools.isDirectoryItself(entry) {
                bytes += FolderListing.allFiles(under: entry, hidden: true).reduce(Int64(0)) {
                    $0 + FileTools.size(of: $1)
                }
                continue
            }
            if elevation ? entry.pathExtension == "hgt" : entry.lastPathComponent.hasSuffix(".osm.pbf") { files += 1 }
            bytes += FileTools.size(of: entry)
        }
        return (files, bytes)
    }

    /// The source folders of the elevation cache holding a tile, by name.
    static func sourcesHoldingTiles(_ cache: URL) -> [String] {
        folders(cache, elevation: true).filter { source in
            guard source.kind == .source || source.kind == .viewfinder else { return false }
            return contents(source.folder).contains {
                $0.pathExtension == "hgt" && CacheNames.isOwn($0.lastPathComponent, in: source.kind)
                    && FileTools.isRegularFile($0)
            }
        }.map(\.name).sorted()
    }
}
