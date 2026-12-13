/// The flags of `kmap build` a profile stores as well, laid over its choices.
struct ChoiceFlags {
    let settings: Settings
    let catalog: StyleCatalog

    func apply(_ asked: inout BuildOptions, to choices: inout BuildChoices) {
        applySwitches(asked, to: &choices)
        applyNumbers(&asked, to: &choices)
        applyWords(&asked, to: &choices)
    }

    private func applySwitches(_ asked: BuildOptions, to choices: inout BuildChoices) {
        choices.contours = asked.switched("contours", choices.contours)
        choices.demLayer = asked.switched("dem", choices.demLayer)
        choices.fixSummits = asked.switched("summits", choices.fixSummits)
        choices.routable = asked.switched("route", choices.routable)
        choices.healRoadEnds = asked.switched("repair-ends", choices.healRoadEnds)
        choices.searchIndex = asked.switched("index", choices.searchIndex)
        choices.splitNameIndex = asked.wordIndex(choices.splitNameIndex)
        choices.houseNumbers = asked.switched("house-numbers", choices.houseNumbers)
        choices.generateSea = asked.switched("sea", choices.generateSea)
        choices.customPOIs = asked.switched("custom-pois", choices.customPOIs)
    }

    private func applyNumbers(_ asked: inout BuildOptions, to choices: inout BuildChoices) {
        choices.contourInterval = asked.number("interval", in: BuildOptions.contourInterval) ?? choices.contourInterval
        choices.parts = asked.number("parts", in: BuildOptions.parts) ?? choices.parts
        let given = asked.overlaps()
        let shape = given.shape ?? BuildChoices.sane(choices.shapeOverlap)
        if let land = given.land, land > shape {
            asked.refused.append(
                "--land-overlap=\(land) is greater than --overlap=\(shape)"
                    + " — land would be drawn where the tile has no data"
            )
        }
        if given.shape != nil { choices.shapeOverlap = shape }
        choices.landOverlap = given.land ?? min(choices.landOverlap, shape)
    }

    private func applyWords(_ asked: inout BuildOptions, to choices: inout BuildChoices) {
        choices.levelsID = asked.word("levels", among: LevelsProfile.all.map(\.id)) ?? choices.levelsID
        choices.labelLanguageID = asked.word("labels", among: LabelLanguage.all.map(\.id)) ?? choices.labelLanguageID
        choices.splitMode =
            asked.word("split", among: BuildOptions.splitModes)
            ?? (asked.flags.has("parts") ? "custom" : choices.splitMode)
        choices.format = asked.word("format", among: BuildOptions.outputFormats) ?? choices.format
        choices.theme = asked.word("theme", among: TypEdit.Theme.allCases.map(\.rawValue)) ?? choices.theme
        choices.styleID = asked.style(in: catalog)?.id ?? choices.styleID
        choices.demSources = asked.sources() ?? choices.demSources
        choices.codePage = asked.codePage() ?? choices.codePage
        choices.productName = asked.productName() ?? choices.productName
        choices.descriptions = asked.descriptions()?.rawValue ?? choices.descriptions
        choices.hiddenFeatures = asked.hidden() ?? choices.hiddenFeatures
        // Among the plans of the levels chosen above.
        if let plan = asked.zoomPlan(forLadder: choices.levels.id, in: settings) {
            choices.zoomPlanID = plan.isBuiltin ? "" : plan.id
        }
    }
}
