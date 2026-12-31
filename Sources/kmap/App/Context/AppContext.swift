import Foundation

/// Shared services and state of every screen.
@MainActor
final class AppContext {
    let settings: SettingsStore
    let theme = Theme.strict
    let toolchain: Toolchain
    let styles = StyleCatalog()
    let packs: PackNewsCheck

    let tools: ToolProbe
    let patch: PatchUpkeep
    let regions: RegionIndexLoader
    let storage: StorageCounter
    let machine = MachineMeter()

    var frame = 0

    /// - Parameters:
    ///   - probe: the list of the tools, by default those of this machine.
    ///   - patchIsStale: by default for the patch of this machine.
    init(
        packs: PackNewsCheck? = nil,
        index: RegionIndex = RegionIndex(),
        probe: (@Sendable () -> [ToolStatus])? = nil,
        patchIsStale: (@Sendable () -> Bool)? = nil
    ) {
        let settings = SettingsStore()
        let toolchain = Toolchain(settings: settings)
        let tools = ToolProbe(toolchain: toolchain, probe: probe)
        self.settings = settings
        self.toolchain = toolchain
        self.packs = packs ?? PackNewsCheck()
        self.tools = tools
        patch = PatchUpkeep(toolchain: toolchain, tools: tools, isStale: patchIsStale)
        regions = RegionIndexLoader(index)
        storage = StorageCounter(settings: settings)
    }
}
