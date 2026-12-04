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

    var frame: Int = 0
    var indexState: RegionIndexState = .idle
    /// Whether the last load reached Geofabrik, rather than falling back on the copy kept.
    private(set) var indexFetched = false
    private var refreshAfterLoad = false

    /// Taken off the render loop, as a probe launches programs and a count walks the disk.
    private(set) var tools: [ToolStatus] = []
    private(set) var toolsProbed = false
    private(set) var overview = StorageOverview()
    /// By pack id. Empty until the toolchain screen asks.
    private(set) var packNews: [String: DataPack.News] = [:]
    private(set) var packsChecked = false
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
    private var askingPacks = false
    /// Set by the tests: the list is theirs, and no probe replaces it.
    private var toolsFrozen = false
    /// No mirror is asked, and nothing overwrites the news.
    private var packsFrozen = false

    init() {
        let settings = SettingsStore()
        let toolchain = Toolchain(settings: settings)
        self.settings = settings
        self.theme = .strict
        self.toolchain = toolchain
    }

    // MARK: The toolchain

    func refreshTools(force: Bool = false) {
        guard !toolsFrozen else { return }
        // The running probe read the folders before the change, so a forced ask is kept.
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
            // The check asks Java, which takes a moment.
            let stale = toolchain.patchIsStale
            await MainActor.run { [weak self] in
                self?.checkingPatch = false
                self?.renewingPatch = stale
            }
            guard stale else { return }
            let renewed = await toolchain.renewStalePatch(log: Log())
            await MainActor.run { [weak self] in
                self?.renewingPatch = false
                if renewed { self?.refreshTools(force: true) }
            }
        }
    }

    /// Not on the schedule of the builds, which can be `never`: opening the screen is the asking.
    func refreshPackNews(force: Bool = false) {
        guard !packsFrozen, !askingPacks else { return }
        if packsChecked && !force { return }
        askingPacks = true
        Task.detached(priority: .utility) { [weak self] in
            let found = await withTaskGroup(of: (String, DataPack.News?).self) { group in
                for pack in DataPack.all where pack.isInstalled {
                    group.addTask { (pack.id, await pack.newer()) }
                }
                var out: [String: DataPack.News] = [:]
                for await (id, news) in group { out[id] = news }
                return out.compactMapValues { $0 }
            }
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.packNews = found
                self.packsChecked = true
                self.askingPacks = false
            }
        }
    }

    /// No probe replaces it: what the machine has installed says nothing about the screen.
    func useForTesting(tools: [ToolStatus]) {
        self.tools = tools
        toolsProbed = true
        toolsFrozen = true
    }

    /// No mirror is asked: an answer after the end of a test has crashed the process.
    func useForTesting(packNews: [String: DataPack.News]) {
        self.packNews = packNews
        packsChecked = true
        packsFrozen = true
    }

    // MARK: The machine and the caches

    func refreshLoad() {
        guard frame - lastLoadFrame >= AppContext.loadEvery else { return }
        lastLoadFrame = frame
        let (sample, ticks) = MachineLoad.read(since: loadTicks)
        loadTicks = ticks
        // A reading with no rate yet keeps the previous CPU figure rather than showing 0.
        load = MachineLoad(
            cpu: sample.cpu ?? load.cpu,
            usedMemory: sample.usedMemory,
            totalMemory: sample.totalMemory
        )
    }

    func refreshOverview(force: Bool = false) {
        guard force || frame - lastOverviewFrame > AppContext.overviewEvery else { return }
        // 1 walk at a time, on a slow folder above all; a forced one runs when it lands.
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
            // Asked to refresh while the start's load runs: done once that one lands.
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
