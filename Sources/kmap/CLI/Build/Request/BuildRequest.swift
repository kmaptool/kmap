import Foundation

struct BuildRequest {
    let choices: BuildChoices
    let style: MapStyle
    let store: SettingsStore
    let maxNodesPerTile: Int?
    let familyID: Int?
    let heapGB: Int?
    let memoryGB: Int?
    let connections: Int?
    let repairRadius: Double?

    /// Nil where a flag was refused: the reasons are in `asked.refused`.
    init?(_ asked: inout BuildOptions, choices: BuildChoices, store: SettingsStore, catalog: StyleCatalog) {
        var choices = choices
        ChoiceFlags(settings: store.settings, catalog: catalog).apply(&asked, to: &choices)
        heapGB = asked.number("heap", in: BuildOptions.heapGB)
        memoryGB = asked.number("memory", in: BuildOptions.memoryGB)
        connections = asked.number("connections", in: BuildOptions.connections)
        maxNodesPerTile = asked.number("max-nodes", in: BuildOptions.nodesPerTile)
        familyID = asked.number("family-id", in: BuildOptions.familyID)
        repairRadius = asked.repairRadius()
        let style = StyleCatalog.find(choices.styleID, in: catalog.availableStyles())
        if style == nil, !asked.flags.has("style") {
            let what = asked.flags.has("profile") ? "style of the profile" : "style"
            asked.refused.append("\(what) not found: \(choices.styleID) — see `kmap styles`")
        }
        guard asked.refused.isEmpty, let style else { return nil }
        self.style = style
        self.choices = choices
        self.store = store
    }

    func recipe(for regions: [Region], in index: RegionIndex) -> BuildRecipe {
        let settings = store.settings
        var recipe = BuildRecipe(
            region: regions[0],
            extraRegions: Array(regions.dropFirst()),
            style: style,
            healRadius: repairRadius ?? BuildRecipe.defaultHealRadius,
            familyID: familyID ?? FamilyIDs(store).id(for: FamilyIDs.key(for: regions)),
            countryOf: index.countries(of: regions),
            outputDirectory: settings.outputURL,
            workRoot: settings.workURL,
            maxNodesPerTile: maxNodesPerTile ?? settings.maxNodesPerTile,
            heapGB: heapGB ?? settings.resolvedHeapGB,
            downloadConnections: connections ?? settings.downloadConnections
        )
        RecipeChoices.apply(
            choices,
            to: &recipe,
            style: style,
            regionCodePage: RegionCodePage.suggested(for: regions[0], in: index),
            plans: settings.zoomPlans
        )
        return recipe
    }
}
