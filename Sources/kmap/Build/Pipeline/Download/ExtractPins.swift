import Foundation

/// Held in the work folder: another kmap may move a newer copy into the cache, and the splitter,
/// which opens its input once a pass, would read 2 files as 1.
struct ExtractPins {
    let workDirectory: URL

    private var folder: URL { workDirectory.appendingPathComponent("extracts", isDirectory: true) }

    func url(of cached: URL) -> URL { folder.appendingPathComponent(cached.lastPathComponent) }

    func pin(_ extracts: [URL]) -> [URL] {
        extracts.map { cached in
            let pinned = url(of: cached)
            FileTools.removeIfPresent(pinned)
            Paths.ensure(folder)
            return FileTools.hardLink(cached, at: pinned) ? pinned : cached
        }
    }

    func release() { FileTools.removeIfPresent(folder) }
}
