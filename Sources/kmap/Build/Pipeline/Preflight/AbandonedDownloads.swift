import Foundation

/// Nothing else removes them, and a data pack may be half fetched.
struct AbandonedDownloads: BuildStep {
    let context: BuildContext

    func sweep() {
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
        if freed > 0 {
            log.append("cleared \(Fmt.bytes(freed)) left by downloads that were never finished")
        }
    }
}
