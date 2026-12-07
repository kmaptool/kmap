import Foundation

final class WorkFolder: BuildStep {
    let context: BuildContext
    private let made = Locked(false)

    init(_ context: BuildContext) { self.context = context }

    var isMade: Bool { made.withLock { $0 } }

    /// An earlier folder of this map goes: every stage remakes its files. So do other maps' after
    /// 3 days. Outside kmap's root only its own work goes, as a user's folder may have the name.
    func prepare() throws {
        let ownRoot = KmapsWork.isOwnRoot(recipe.workRoot)
        var freed: Int64 = 0
        if FileTools.exists(workDirectory) {
            guard ownRoot || KmapsWork.isKmaps(workDirectory) else {
                throw BuildError.workFolderNotKmaps(Paths.display(workDirectory))
            }
            freed += FileTools.treeSize(of: workDirectory)
            FileTools.removeIfPresent(workDirectory)
        }
        freed += removeUnmarked()
        if !settings.settings.keepWorkFiles {
            freed += WorkSweep(root: recipe.workRoot, keeping: workDirectory).run()
        }
        Paths.ensure(workDirectory)
        do {
            try FileTools.write("", to: workDirectory.appendingPathComponent(KmapsWork.marker))
        } catch {
            throw BuildError.workFolderUnwritable(Paths.display(workDirectory))
        }
        made.withLock { $0 = true }
        if freed > 0 { log.append("cleared \(Fmt.bytes(freed)) of work files left by earlier builds") }
    }

    func cleanUp() {
        guard !settings.settings.keepWorkFiles else {
            keep()
            log.append("work files kept in \(Paths.display(workDirectory))")
            return
        }
        let freed = FileTools.treeSize(of: workDirectory)
        FileTools.removeIfPresent(workDirectory)
        log.ok("cleaned up work files\(freed > 0 ? " · freed \(Fmt.bytes(freed))" : "")")
    }

    func leave() {
        guard !settings.settings.keepWorkFiles else { return keep() }
        log.append(
            "the work files stay in \(Paths.display(workDirectory)) (\(Fmt.bytes(FileTools.treeSize(of: workDirectory))))"
                + " until a later build clears them"
        )
    }

    private func keep() {
        try? FileTools.write("", to: workDirectory.appendingPathComponent(KmapsWork.keptMarker))
    }

    /// Under the name without the id mark, if kmap's, not kept and not held.
    /// - Returns: the bytes freed.
    private func removeUnmarked() -> Int64 {
        let unmarked = recipe.workRoot.appendingPathComponent(recipe.areaSlug, isDirectory: true)
        guard recipe.slug != recipe.areaSlug, FileTools.exists(unmarked), KmapsWork.isKmaps(unmarked),
            !FileTools.exists(unmarked.appendingPathComponent(KmapsWork.keptMarker))
        else { return 0 }
        Paths.ensure(Paths.locks)
        let held = HeldLock(trying: FolderLock.url(FolderLock.workPrefix, for: unmarked))
        defer { withExtendedLifetime(held) {} }
        guard held?.isHeld == true else { return 0 }
        let size = FileTools.treeSize(of: unmarked)
        return (try? FileTools.remove(unmarked)) == nil ? 0 : size
    }
}
