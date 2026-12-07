import Foundation

struct WorkSweep {
    /// Renamed before removal, so the lock is held only a moment.
    private static let sweptPrefix = ".kmap-swept-"

    private static let abandonedAfter: TimeInterval = 3 * 86_400

    let root: URL
    let keeping: URL

    func run() -> Int64 {
        var freed: Int64 = 0
        func abandoned(_ folder: URL) -> Bool {
            // By the mark alone: a guess could take the user's folder.
            guard !FileTools.exists(folder.appendingPathComponent(KmapsWork.keptMarker)),
                let touched = FileTools.modified(of: folder.appendingPathComponent(KmapsWork.marker))
            else { return false }
            return Date().timeIntervalSince(touched) > Self.abandonedAfter
        }
        for folder in FileTools.contents(of: root)
        where FileTools.isDirectoryItself(folder) && folder.lastPathComponent != keeping.lastPathComponent
            && abandoned(folder)
        {
            // Moved aside under the lock and removed after, or a build of that map starting
            // meanwhile is told another runs.
            let aside = root.appendingPathComponent(Self.sweptPrefix + UUID().uuidString.prefix(8))
            var held = HeldLock(trying: FolderLock.url(FolderLock.workPrefix, for: folder))
            let moved = held != nil && abandoned(folder) && (try? FileTools.move(folder, to: aside)) != nil
            held = nil
            guard moved else { continue }
            freed += FileTools.treeSize(of: aside)
            FileTools.removeIfPresent(aside)
        }
        // Left by a sweep stopped midway.
        for name in (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        where name.hasPrefix(Self.sweptPrefix) {
            let aside = root.appendingPathComponent(name)
            freed += FileTools.treeSize(of: aside)
            FileTools.removeIfPresent(aside)
        }
        return freed
    }
}
