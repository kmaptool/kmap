import Foundation

/// Held in the work folder: another kmap may move a newer copy into the cache, and the splitter,
/// which opens its input once a pass, would read 2 files as 1.
struct ExtractPins {
    let workDirectory: URL

    private var folder: URL { workDirectory.appendingPathComponent("extracts", isDirectory: true) }

    func url(of cached: URL) -> URL { folder.appendingPathComponent(cached.lastPathComponent) }

    /// What the build reads: the extract in the cache where it cannot be held, as on another disk.
    func held(_ cached: URL) -> URL {
        let pinned = url(of: cached)
        return FileTools.exists(pinned) ? pinned : cached
    }

    /// - Returns: false where another kmap has just put the extract aside.
    func pin(_ cached: URL) -> Bool {
        let pinned = url(of: cached)
        FileTools.removeIfPresent(pinned)
        Paths.ensure(folder)
        return SuspectExtract.holding(cached) {
            FileTools.hardLink(FileTools.resolvingLinks(cached), at: pinned) || FileTools.exists(cached)
        }
    }

    func release() { FileTools.removeIfPresent(folder) }
}
