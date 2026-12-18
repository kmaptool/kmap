import Foundation

/// Shared services and state of every screen. Background work writes it through `MainActor.run`.
@MainActor
final class AppContext {
    static let loadEvery = 10
    /// In frames. The elevation cache is thousands of files, so it is counted less often.
    static let overviewEvery = 20
    static let elevationEvery = 300
    private static let never = -1000

    let settings: SettingsStore
    let theme: Theme
    let toolchain: Toolchain
    let styles = StyleCatalog()
    let index = RegionIndex()
    let packs: PackNewsCheck

    var frame: Int = 0
    var indexState: RegionIndexState = .idle
    /// Whether the last load reached Geofabrik, not the cached copy.
    private(set) var indexFetched = false
    private var refreshAfterLoad = false

    /// Taken off the render loop, as a probe launches programs and a count walks the disk.
    private(set) var tools: [ToolStatus] = []
    private(set) var toolsProbed = false
    private(set) var overview = StorageOverview()
    /// No install runs while an older patch is rebuilt.
    private(set) var renewingPatch = false
    private(set) var checkingPatch = false

    private(set) var load = MachineLoad(cpu: nil, usedMemory: 0, totalMemory: 0)
    private var loadTicks: MachineLoad.Ticks?
    private var lastLoadFrame = AppContext.never
    private var lastOverviewFrame = AppContext.never
    private var lastElevationFrame = AppContext.never
    private var probing = false
    private var probeAgain = false
    private var countingOverview = false
    private var countAgain = false
    /// Set by the tests: the list is theirs, and no probe replaces it.
    private var toolsFrozen = false

    init(packs: PackNewsCheck? = nil) {
        self.packs = packs ?? PackNewsCheck()
        let settings = SettingsStore()
        let toolchain = Toolchain(settings: settings)
        self.settings = settings
        self.theme = .strict
        self.toolchain = toolchain
    }

    // MARK: The toolchain

    func refreshTools(force: Bool = false) {
        guard !toolsFrozen else { return }
        // The running probe may predate the change, so a forced one runs after it.
        if probing { probeAgain = probeAgain || force; return }
        if toolsProbed && !force { return }
        probing = true
        if force { toolchain.invalidate() }
        // Detached: a Task made here would run on the main actor.
        let toolchain = self.toolchain
        Task.detached(priority: .utility) { [weak self] in
            guard let self else { return }
            let probed = toolchain.status()
            await MainActor.run {
                self.tools = probed
                self.toolsProbed = true
                self.probing = false
                if self.probeAgain {
                    self.probeAgain = false
                    self.refreshTools(force: true)
                }
            }
        }
    }

    /// Rebuilds the mkgmap patch an older kmap left. Nothing where it was never installed.
    func renewPatchIfStale() {
        guard !toolsFrozen, !renewingPatch, !checkingPatch else { return }
        checkingPatch = true
        let toolchain = self.toolchain
        Task.detached(priority: .utility) { [weak self] in
            // The check runs Java.
            let stale = toolchain.patchIsStale
            await MainActor.run { [weak self] in
                self?.checkingPatch = false
                self?.renewingPatch = stale
            }
            guard stale else { return }
            await PatchRenewal.shared.run(toolchain, log: Log())
            await MainActor.run { [weak self] in
                self?.renewingPatch = false
                self?.refreshTools(force: true)
            }
        }
    }

    /// No probe replaces it.
    func useForTesting(tools: [ToolStatus]) {
        self.tools = tools
        toolsProbed = true
        toolsFrozen = true
    }

    // MARK: The machine and the caches

    func refreshLoad() {
        guard frame - lastLoadFrame >= AppContext.loadEvery else { return }
        lastLoadFrame = frame
        let (sample, ticks) = MachineLoad.read(since: loadTicks)
        loadTicks = ticks
        // A reading without a rate yet keeps the previous CPU figure, not 0.
        load = MachineLoad(
            cpu: sample.cpu ?? load.cpu,
            usedMemory: sample.usedMemory,
            totalMemory: sample.totalMemory
        )
    }

    func refreshOverview(force: Bool = false) {
        guard force || frame - lastOverviewFrame > AppContext.overviewEvery else { return }
        // 1 walk at a time. A forced one runs after the current one.
        if countingOverview { countAgain = countAgain || force; return }
        countingOverview = true
        lastOverviewFrame = frame
        let walkElevation = force || frame - lastElevationFrame > AppContext.elevationEvery
        if walkElevation { lastElevationFrame = frame }
        let previousElevation = overview.elevation
        let outputURL = settings.settings.outputURL
        Task.detached(priority: .utility) { [weak self] in
            guard let self else { return }
            let extracts = CacheClearing.preview(Paths.pbfCache, elevation: false)
            let snapshot = StorageOverview(
                cachedExtracts: extracts.files,
                cachedBytes: extracts.bytes,
                cachedAny: extracts.any,
                builtMaps: BuiltMaps.outputs(under: outputURL).count,
                elevation: walkElevation ? ElevationOverview.sample() : previousElevation
            )
            await MainActor.run {
                self.overview = snapshot
                self.countingOverview = false
                if self.countAgain {
                    self.countAgain = false
                    self.refreshOverview(force: true)
                }
            }
        }
    }

    // MARK: The region index

    /// A failed load stays failed until `force`, as screens call this every frame.
    func loadIndexIfNeeded(force: Bool = false) {
        if case .loading = indexState {
            // A forced load during the first one runs after it.
            if force { refreshAfterLoad = true }
            return
        }
        if case .ready = indexState, !force { return }
        if case .failed = indexState, !force { return }
        indexState = .loading
        Task { [weak self] in
            guard let self else { return }
            do {
                self.indexFetched = try await self.index.load(forceRefresh: force)
                self.indexState = .ready
            } catch {
                self.indexState = .failed(error.localizedDescription)
            }
            if self.refreshAfterLoad {
                self.refreshAfterLoad = false
                self.loadIndexIfNeeded(force: true)
            }
        }
    }
}
