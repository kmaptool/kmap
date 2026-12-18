import Foundation

/// Nothing else removes them, and a data pack may be half fetched.
struct AbandonedDownloads: BuildStep {
    let context: BuildContext

    func sweep() {
        StagingSweep.run()
        // A cache may be the user's own folder.
        let folders =
            CacheClearing.folders(Paths.hgtCache, elevation: true)
            + CacheClearing.folders(Paths.pbfCache, elevation: false)
        let freed =
            folders.reduce(Int64(0)) { sum, entry in
                sum
                    + PartFiles.sweepAbandoned(in: entry.folder, topOnly: true) {
                        CacheClearing.isOwn($0, in: entry.kind)
                    }
            }
            + PartFiles.sweepAbandoned(in: Paths.tools)
            + DataPack.all.reduce(Int64(0)) { $0 + sweep(behind: $1) }
        if freed > 0 {
            log.append("cleared \(Fmt.bytes(freed)) left by downloads that were never finished")
        }
    }

    /// The folder is the user's.
    private func sweep(behind pack: DataPack) -> Int64 {
        let staging = DataPackFetch.staging(for: pack.target)
        guard FileTools.type(of: pack.file) == .typeSymbolicLink else { return 0 }
        return PartFiles.sweepAbandoned(in: staging.deletingLastPathComponent(), topOnly: true) {
            $0 == staging.lastPathComponent
        }
    }
}
