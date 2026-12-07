import Foundation

/// Records and keeps mkgmap's warm start. A failure costs the warm start, not the build.
struct WarmStart: BuildStep {
    private static let leastRoom: Int64 = 2_000_000_000

    let context: BuildContext
    let launcher: MkgmapLauncher

    func plan() async throws -> WarmStartPlan {
        var warm = JavaWarmStart.plan(java: launcher.java, jar: launcher.jar, heapGB: recipe.heapGB, recording: true)
        WarmStartFiles.prepare(for: warm)
        for stale in WarmStartFiles.leftovers(keeping: warm.cache) { FileTools.removeIfPresent(stale) }
        if warm.recording != nil {
            // A JVM that cannot record fails the run, so it is probed first.
            if try await canRecord(warm) {
                log.append("recording a warm start for mkgmap: this compile is slower, the next ones faster")
            } else {
                if refuse(warm) {
                    log.append("this Java does not record a warm start for mkgmap; compiling without one")
                }
                WarmStartFiles.discard(warm)
                warm = WarmStartPlan(cache: warm.cache)
            }
        }
        return warm
    }

    /// A short run is not worth recording.
    func reading() -> WarmStartPlan {
        let warm = JavaWarmStart.plan(java: launcher.java, jar: launcher.jar, heapGB: recipe.heapGB, recording: false)
        WarmStartFiles.prepare(for: warm)
        return warm
    }

    /// Named only when whole.
    func keep(_ warm: WarmStartPlan) async {
        guard let recording = warm.recording, let cache = warm.cache else { return }
        let pending = WarmStartFiles.pending(for: recording)
        defer { WarmStartFiles.discard(warm) }
        guard FileTools.exists(recording),
            let options = JavaWarmStart.assembly(warm, jar: launcher.jar, heapGB: recipe.heapGB)
        else { return }
        let made = try? await control.makeRunner().run(
            launcher.java.path,
            launcher.java.command(options),
            allowFailure: true
        ) { _ in }
        // A failed JVM may leave part of a cache.
        guard made?.exitCode == 0, FileTools.size(of: pending) > 0 else {
            guard !control.isCancelled, refuse(warm) else { return }
            log.warn("mkgmap's warm start could not be made from what was recorded; compiling without one for now")
            return
        }
        if !FileTools.exists(cache) { try? FileTools.move(pending, to: cache) }
        guard FileTools.exists(cache) else { return }
        log.append("mkgmap starts warm from now on (\(Fmt.bytes(FileTools.size(of: cache))) kept in the cache)")
    }

    /// On a version-only run, so a refusal shows before the compile.
    private func canRecord(_ warm: WarmStartPlan) async throws -> Bool {
        guard let probe = JavaWarmStart.probe(warm, jar: launcher.jar, heapGB: recipe.heapGB) else { return false }
        defer { FileTools.removeIfPresent(probe.recording) }
        let ran = try? await control.makeRunner().run(
            launcher.java.path,
            launcher.java.command(probe.options),
            allowFailure: true
        ) { _ in }
        try control.stopIfCancelled()
        return ran?.exitCode == 0 && FileTools.size(of: probe.recording) > 0
    }

    /// Not on a nearly full disk, the likelier cause.
    /// - Returns: whether it was marked.
    private func refuse(_ warm: WarmStartPlan) -> Bool {
        guard let cache = warm.cache else { return false }
        let free = FileTools.freeSpaceBytes(at: PathResolution.nearestPresent(cache))
        if free > 0, free < Self.leastRoom {
            log.append("only \(Fmt.bytes(free)) free for mkgmap's warm start; compiling without one this time")
            return false
        }
        WarmStartFiles.refuse(warm)
        return true
    }
}
