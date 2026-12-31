import Foundation

/// Counts the caches and the built maps in the background.
@MainActor
final class StorageCounter {
    private static let framesBetween = 20
    /// The elevation cache has thousands of files.
    private static let framesBetweenElevation = 300

    private(set) var overview = StorageOverview()

    private let settings: SettingsStore
    private var lastFrame: Int?
    private var lastElevationFrame: Int?
    private var running = false
    private var again = false

    init(settings: SettingsStore) { self.settings = settings }

    func refresh(at frame: Int, force: Bool = false) {
        guard force || Self.isDue(lastFrame, at: frame, every: Self.framesBetween) else { return }
        // A forced count runs after the current one.
        if running { again = again || force; return }
        running = true
        lastFrame = frame
        let countsElevation = force || Self.isDue(lastElevationFrame, at: frame, every: Self.framesBetweenElevation)
        if countsElevation { lastElevationFrame = frame }
        let previous = overview.elevation
        let output = settings.settings.outputURL
        Task.detached(priority: .utility) { [weak self] in
            let extracts = CacheClearing.preview(Paths.pbfCache, elevation: false)
            let counted = StorageOverview(
                cachedExtracts: extracts.files,
                cachedBytes: extracts.bytes,
                cachedAny: extracts.any,
                builtMaps: MapOutputs.found(under: output).count,
                elevation: countsElevation ? ElevationOverview.sample() : previous
            )
            await self?.end(with: counted, at: frame)
        }
    }

    private static func isDue(_ last: Int?, at frame: Int, every: Int) -> Bool {
        last.map { frame - $0 > every } ?? true
    }

    private func end(with counted: StorageOverview, at frame: Int) {
        overview = counted
        running = false
        guard again else { return }
        again = false
        refresh(at: frame, force: true)
    }
}
