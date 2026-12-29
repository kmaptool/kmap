import Foundation

/// Nothing else removes them, and a data pack may be half fetched.
struct AbandonedDownloads: BuildStep {
    let context: BuildContext

    func sweep() {
        StagingSweep.run()
        // A cache may be the user's own folder.
        let folders =
            CacheInventory.folders(Paths.hgtCache, elevation: true)
            + CacheInventory.folders(Paths.pbfCache, elevation: false)
        let freed =
            folders.reduce(Int64(0)) { $0 + sweep($1.folder, $1.kind) }
            + AbandonedParts.sweep(in: Paths.tools, topOnly: true) { Self.isOfAnInstall($0) }
            + GEDTM30Chunks().dropStale()
            + DataPack.all.reduce(Int64(0)) { $0 + sweep(behind: $1) }
            + AbandonedParts.sweep(whole: DataPack.all.map { DataPackFetch.staging(for: $0.target) })
        if freed > 0 {
            log.append("cleared \(Fmt.bytes(freed)) left by downloads that were never finished")
        }
    }

    /// A person may keep parts of other downloads beside the tools.
    private static func isOfAnInstall(_ part: URL) -> Bool {
        let name = part.deletingPathExtension().lastPathComponent
        return StagingSweep.isArchive(name)
            || DataPack.all.contains {
                [$0.file, DataPackFetch.staging(for: $0.file)].map(\.lastPathComponent).contains(name)
            }
    }

    /// Listed once: a cache may have tens of thousands of tiles.
    private func sweep(_ folder: URL, _ kind: CacheFolderKind) -> Int64 {
        let entries = CacheInventory.contents(folder)
        ElevationPart.removeAbandoned(among: entries, of: kind)
        if kind == .viewfinder { ViewfinderStaging.removeAbandoned(among: entries, in: folder) }
        // Those that came whole and were not put in place.
        let whole = CacheInventory.ownEntries(among: entries, in: folder, kind: kind) {
            [ExtractLanding.ending, CacheNames.assembling].contains($0.pathExtension)
        }
        return AbandonedParts.sweep(among: entries) { CacheInventory.isOwnPart($0, in: kind) }
            + AbandonedParts.sweep(whole: whole)
    }

    /// The folder is the user's.
    private func sweep(behind pack: DataPack) -> Int64 {
        let staging = DataPackFetch.staging(for: pack.target)
        guard FileTools.type(of: pack.file) == .typeSymbolicLink else { return 0 }
        return AbandonedParts.sweep(in: staging.deletingLastPathComponent(), topOnly: true) {
            $0.deletingPathExtension().lastPathComponent == staging.lastPathComponent
        }
    }
}
