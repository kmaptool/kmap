import Foundation

extension BuildRecipe {
    var choices: BuildChoices {
        BuildChoices(
            styleID: style.id,
            contours: contours,
            contourInterval: contourInterval,
            demLayer: demLayer,
            fixSummits: fixSummits,
            demSources: demSources,
            levelsID: levels.id,
            labelLanguageID: LabelLanguage.all
                .first { $0.tagList == nameTagList }?.id ?? LabelLanguage.local.id,
            codePage: codePage,
            routable: routable,
            healRoadEnds: healRoadEnds,
            searchIndex: searchIndex,
            splitNameIndex: splitNameIndex,
            houseNumbers: houseNumbers,
            generateSea: generateSea,
            zoomPlanID: zoomPlan.isBuiltin ? "" : zoomPlan.id,
            productName: productName,
            descriptions: descriptions.rawValue,
            customPOIs: customPOIs,
            hiddenFeatures: hidden.sorted(),
            splitMode: splitMode.settingsID,
            parts: splitMode.fileCount > 0 ? splitMode.fileCount : 1,
            format: format.rawValue,
            theme: theme.rawValue,
            shapeOverlap: shapeOverlap,
            landOverlap: landOverlap
        )
    }

    /// The regions, the family id, the output folder and the tile count stay.
    /// - Parameters:
    ///   - style: nil while the named style is being searched for; the current style stays.
    ///   - regionCodePage: for a profile with the code page left open.
    mutating func apply(
        _ choices: BuildChoices,
        style: MapStyle?,
        regionCodePage: Int,
        plans: [ZoomPlan]
    ) {
        if let style { self.style = style }
        contours = choices.contours
        contourInterval = choices.contourInterval
        demLayer = choices.demLayer
        fixSummits = choices.fixSummits
        demSources = CopernicusDEM.canonicalSourceList(choices.demSources)
        levels = choices.levels
        zoomPlan = choices.zoomPlan(among: plans)
        nameTagList =
            LabelLanguage.all
            .first { $0.id == choices.labelLanguageID }?.tagList ?? ""
        codePage = choices.codePage != 0 ? choices.codePage : regionCodePage
        productName = choices.productName
        routable = choices.routable
        healRoadEnds = choices.healRoadEnds
        searchIndex = choices.searchIndex
        splitNameIndex = choices.splitNameIndex
        houseNumbers = choices.houseNumbers
        generateSea = choices.generateSea
        descriptions = BuildRecipe.DescriptionCarrier(rawValue: choices.descriptions) ?? .off
        customPOIs = choices.customPOIs
        hidden = Set(choices.hiddenFeatures)
        splitMode = SplitMode(settingsID: choices.splitMode, count: choices.parts)
        format = OutputFormat(rawValue: choices.format) ?? .img
        theme = TypEdit.Theme(rawValue: choices.theme) ?? .all
        shapeOverlap = BuildChoices.sane(choices.shapeOverlap)
        landOverlap = min(BuildChoices.sane(choices.landOverlap), shapeOverlap)
    }

    /// A code page of 0 counts as the region's own. The style is compared by the id asked for,
    /// which differs from the id in use while a borrowed TYP is being located.
    func matches(_ choices: BuildChoices, regionCodePage: Int, askedStyleID: String) -> Bool {
        var mine = self.choices
        mine.styleID = askedStyleID
        var theirs = choices
        if theirs.codePage == 0 { theirs.codePage = regionCodePage }
        theirs.demSources = CopernicusDEM.canonicalSourceList(theirs.demSources)
        return mine == theirs
    }
}
