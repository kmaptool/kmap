import Foundation

final class BuildLocks: BuildStep {
    let context: BuildContext
    private let held = Locked<[HeldLock]>([])

    init(_ context: BuildContext) { self.context = context }

    func take() async throws {
        Paths.ensure(Paths.locks)
        FolderLock.removeOld()
        // Builds of 1 region share the work folder; others may share the output.
        guard let work = HeldLock(trying: FolderLock.url(FolderLock.workPrefix, for: workDirectory)) else {
            throw BuildError.alreadyBuilding(recipe.mapName)
        }
        guard let output = HeldLock(trying: FolderLock.url(FolderLock.outputPrefix, for: recipe.destinationDirectory))
        else { throw BuildError.outputInUse(Paths.display(recipe.destinationDirectory)) }
        held.withLock { $0 = [work, output] }
        // Taken only while an install swaps a tool or a cache is cleared.
        for lock in [
            Toolchain.inUseLock, CacheClearing.inUseLock(elevation: false), CacheClearing.inUseLock(elevation: true)
        ] {
            if let free = HeldLock(trying: lock, shared: true) {
                held.withLock { $0.append(free) }
                continue
            }
            log.append("waiting for an install or a cache clear to end")
            guard let freed = await HeldLock.waiting(for: lock, shared: true) else { throw CancellationError() }
            held.withLock { $0.append(freed) }
        }
    }

    func release() { held.withLock { $0 = [] } }
}
