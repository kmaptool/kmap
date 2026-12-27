import Foundation

/// Deletes only kmap's own files, by name and place: a cache may be a link, a junction or a
/// disk of the person's. No folder goes whole but kmap's staging.
enum CacheClearing {
    /// The ending of a GeoTIFF under way.
    static let assembling = "assembling"
    private static let extractEnding = ".osm.pbf"

    /// Shared by the builds and exclusive to a clear, so that neither starts during the other.
    static func inUseLock(elevation: Bool) -> URL {
        Paths.locks.appendingPathComponent(elevation ? "elevation-in-use.lock" : "extracts-in-use.lock")
    }

    /// For all that reads or fills a cache: no clear starts while the lock is held.
    /// - Returns: nil where the wait for a clear was cancelled.
    static func holdingOff(elevation: Bool) async -> HeldLock? {
        Paths.ensure(Paths.locks)
        return await HeldLock.waiting(for: inUseLock(elevation: elevation), shared: true)
    }

    // MARK: What is kmap's

    /// The elevation cache's source folders: each source's, and those no source fills.
    static var sourceFolders: [String] {
        DEMSources.all.map(\.directoryName) + DEMSources.unfilledFolders
    }

    private static var viewfinderFolders: [String] { ViewfinderDEM.allCases.map(\.directoryName) }

    /// Whether kmap writes a file or folder of that name into a folder of that kind. Parts of
    /// downloads, layouts, marks, unpacked archives and copies set aside are included.
    static func isOwn(_ name: String, in kind: CacheFolderKind) -> Bool {
        let name = FileTools.original(ofAside: name) ?? name
        switch kind {
        case .elevationTop:
            let indexes = ViewfinderDEM.allCases.map(\.indexFile.lastPathComponent)
            return indexes.contains(name) || (name.hasPrefix("hgtIndex_") && name.hasSuffix(".txt"))
        case .source, .viewfinder:
            if kind == .viewfinder && ViewfinderStaging.isOwnName(name) { return true }
            let name = ElevationPart.whole(name) ?? name
            if name == HGTSeamRecord.fileName { return true }
            guard let rest = afterCell(name) else { return false }
            if rest == ".hgt" || rest == ".tif" { return true }
            return rest.hasPrefix(".") && (rest.hasSuffix(".sea") || rest.hasSuffix(".out"))
        case .tifs:
            guard let rest = afterCell(name) else { return false }
            return rest == ".tif" || isDownload(rest, of: "." + assembling)
        case .chunks:
            return GEDTM30Chunks.isName(name)
        case .extracts:
            guard !name.hasPrefix("."), let at = name.range(of: extractEnding), at.lowerBound > name.startIndex else {
                return false
            }
            let rest = name[at.upperBound...]
            guard rest.isEmpty || rest.hasPrefix(".") else { return false }
            return rest.split(separator: ".", omittingEmptySubsequences: false).dropFirst().allSatisfy {
                ["stamp", "layout", "joined", "suspect", "new"].contains($0) || isPart($0)
            }
        }
    }

    /// What follows a cell name, `N54E019`, as kmap writes it; nil where none leads.
    private static func afterCell(_ name: String) -> Substring? {
        guard let cell = DegreeCell(file: name), name.hasPrefix(cell.name) else { return nil }
        let rest = name.dropFirst(DegreeCell.nameLength)
        return rest.isEmpty ? nil : rest
    }

    /// `<suffix>`, or a download of it under way.
    private static func isDownload(_ rest: Substring, of suffix: String) -> Bool {
        rest.hasPrefix(suffix) && PartFiles.isDownloadTail(rest.dropFirst(suffix.count))
    }

    private static func isPart(_ text: Substring) -> Bool {
        text.hasPrefix("part") && PartFiles.isDownloadTail("." + text)
    }

    // MARK: Where it lies

    static func contents(_ folder: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    }

    /// The folders a clear empties, resolved, each once: the cache, its source folders and the
    /// downloads beside it. One leading back to the cache, or above it, is left.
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

    /// The entries of kmap in a folder: files, and folders of unpacked archives. A bare extract, a
    /// copy or a part of it needs its stamp, or the name of a region in the Geofabrik index, as a
    /// build replaces such a file. `isWanted` is checked first, before the index is read.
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
            guard isWanted(entry), isOwn(name, in: kind) else { return false }
            if kind == .extracts, let extract = extract(ofPlain: name) {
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
        guard isOwn(part.deletingPathExtension().lastPathComponent, in: kind) else { return false }
        guard kind == .extracts, let extract = extract(ofPlain: part.lastPathComponent) else { return true }
        return FileTools.exists(part.deletingLastPathComponent().appendingPathComponent(extract + ".stamp"))
            || regionExtractNames(index: index).contains(extract)
    }

    /// The extract of a name that a person may give a file too, with 1 of the common endings at
    /// most. Nil for a name that only kmap gives.
    private static func extract(ofPlain name: String) -> String? {
        let marks = name.range(of: extractEnding).map { name[$0.upperBound...].split(separator: ".") } ?? []
        guard marks.count < 2, marks.allSatisfy({ $0 == "new" || isPart($0) }) else { return nil }
        return marks.first.map { String(name.dropLast($0.count + 1)) } ?? name
    }

    private static func entries(_ cache: URL, elevation: Bool, index: URL) -> [URL] {
        folders(cache, elevation: elevation).flatMap {
            ownEntries(among: contents($0.folder), in: $0.folder, kind: $0.kind, index: index)
        }
    }

    /// The names kmap gives the extracts of the regions in the Geofabrik index at `index`,
    /// read again only when the index changes.
    static func regionExtractNames(index: URL) -> Set<String> {
        let modified = FileTools.modified(of: index)
        if let held = extractNames.withLock({ $0[index.path] }), held.modified == modified { return held.names }
        let regions = (try? Data(contentsOf: index)).flatMap { try? RegionIndex.tables(from: $0).regions } ?? [:]
        let names = Set(regions.keys.map { Paths.cachedExtract(forRegion: $0).lastPathComponent })
        extractNames.withLock { $0[index.path] = (modified, names) }
        return names
    }

    private static let extractNames = Locked([String: (modified: Date?, names: Set<String>)]())

    /// Tiles, or extracts, among the entries, and the bytes of all of them.
    static func tally(_ entries: [URL], elevation: Bool) -> (files: Int, bytes: Int64) {
        var files = 0
        var bytes: Int64 = 0
        for entry in entries {
            if FileTools.isDirectoryItself(entry) {
                bytes += FileTools.allFiles(under: entry, hidden: true).reduce(Int64(0)) { $0 + FileTools.size(of: $1) }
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
                $0.pathExtension == "hgt" && isOwn($0.lastPathComponent, in: source.kind) && FileTools.isRegularFile($0)
            }
        }.map(\.name).sorted()
    }

    /// What a clear would delete, and whether anything at all: a mark may weigh 0.
    static func preview(
        _ cache: URL,
        elevation: Bool,
        index: URL = Paths.indexCache
    ) -> (files: Int, bytes: Int64, any: Bool) {
        let found = entries(cache, elevation: elevation, index: index)
        let counted = tally(found, elevation: elevation)
        return (counted.files, counted.bytes, !found.isEmpty)
    }

    // MARK: Clearing

    /// Deletes kmap's own files. Returns what went: a file that would not go is not counted.
    static func clear(_ cache: URL, elevation: Bool, index: URL = Paths.indexCache) -> (files: Int, bytes: Int64) {
        let found = entries(cache, elevation: elevation, index: index)
        let before = tally(found, elevation: elevation)
        for entry in found { FileTools.removeIfPresent(entry) }
        let after = tally(found.filter(FileTools.exists), elevation: elevation)
        return (before.files - after.files, before.bytes - after.bytes)
    }
}
