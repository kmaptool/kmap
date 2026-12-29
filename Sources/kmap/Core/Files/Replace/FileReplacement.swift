import Foundation

/// Puts new files in the place of others.
enum FileReplacement {
    /// `destination` is set aside until `fresh` is in place, and put back on a failure.
    static func replace(_ destination: URL, with fresh: URL, aside: (URL) -> URL = SideNames.aside) throws {
        try replace([(destination, fresh)], aside: aside)
    }

    /// All or none: the old ones are set aside until every new one is in place, and put back on a
    /// failure. A folder is not replaced by a file, which would remove its content.
    static func replace(
        _ pairs: [(destination: URL, fresh: URL)],
        aside: (URL) -> URL = SideNames.aside
    ) throws {
        for pair in pairs where !FileTools.isDirectory(pair.fresh) { try refuseFolder(at: pair.destination) }
        #if !os(Windows)
        // 1 file is replaced by an atomic rename on Unix, with nothing set aside.
        if pairs.count == 1, let pair = pairs.first, !FileTools.isDirectoryItself(pair.destination),
            !FileTools.isDirectoryItself(pair.fresh)
        {
            return try replaceAtOnce(pair.destination, with: pair.fresh)
        }
        #endif
        var asides: [(destination: URL, aside: URL)] = []
        var landed: [(destination: URL, fresh: URL)] = []
        do {
            for pair in pairs where FileTools.isTaken(pair.destination) {
                let kept = aside(pair.destination)
                FileTools.removeIfPresent(kept)
                try FileTools.move(pair.destination, to: kept)
                asides.append((pair.destination, kept))
            }
            for pair in pairs {
                try land(pair.fresh, at: pair.destination)
                landed.append(pair)
            }
        } catch {
            for pair in landed.reversed() { try? FileTools.move(pair.destination, to: pair.fresh) }
            for pair in asides.reversed() { try? FileTools.move(pair.aside, to: pair.destination) }
            throw error
        }
        for pair in asides { FileTools.removeIfPresent(pair.aside) }
    }

    static func refuseFolder(at url: URL) throws {
        guard !FileTools.isDirectoryItself(url) else { throw FolderInTheWay(folder: url) }
    }

    /// Settles what a killed `replace` left, all or none too: where 1 of those set aside has no new
    /// one, all go back, that one last, so that a set left halfway is still recognised.
    static func settle(_ originals: [URL]) {
        let kept = originals.filter { FileTools.isTaken(SideNames.aside($0)) }
        let missing = kept.filter { !FileTools.isTaken($0) }
        guard !missing.isEmpty else { return FileTools.removeIfPresent(kept.map(SideNames.aside)) }
        for original in kept.filter(FileTools.isTaken) + missing {
            FileTools.removeIfPresent(original)
            guard (try? FileTools.move(SideNames.aside(original), to: original)) != nil else { return }
        }
    }

    /// Removes the copies that a killed kmap left in a folder. Not while another may be making one.
    static func removeCopies(in folder: URL) {
        for entry in (try? FolderListing.entries(of: folder)) ?? [] where SideNames.isCopy(entry.lastPathComponent) {
            FileTools.removeIfPresent(entry)
        }
    }

    #if !os(Windows)
    private static func replaceAtOnce(_ destination: URL, with fresh: URL) throws {
        do {
            try POSIXRename.replacing(fresh, to: destination)
        } catch POSIXError.EXDEV {
            try copyBeside(fresh, destination) { try POSIXRename.replacing($0, to: destination) }
        }
    }
    #endif

    private static func land(_ fresh: URL, at destination: URL) throws {
        if (try? FileTools.rename(fresh, to: destination)) != nil { return }
        try copyBeside(fresh, destination) { try FileTools.rename($0, to: destination) }
    }

    /// From another volume, so that a half copied file never has the name.
    private static func copyBeside(_ fresh: URL, _ destination: URL, _ putInPlace: (URL) throws -> Void) throws {
        let beside = SideNames.copy(of: destination)
        defer { FileTools.removeIfPresent(beside) }
        try FileTools.copy(fresh, to: beside)
        try putInPlace(beside)
        FileTools.removeIfPresent(fresh)
    }
}
