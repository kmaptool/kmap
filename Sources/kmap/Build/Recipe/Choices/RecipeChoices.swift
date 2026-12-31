/// The choices of a recipe, which a profile keeps.
enum RecipeChoices {
    static func of(_ recipe: BuildRecipe) -> BuildChoices {
        var choices = BuildChoices()
        choices.styleID = recipe.style.id
        choices.contours = recipe.contours
        choices.contourInterval = recipe.contourInterval
        choices.demLayer = recipe.demLayer
        choices.fixSummits = recipe.fixSummits
        choices.demSources = recipe.demSources
        choices.levelsID = recipe.levels.id
        choices.labelLanguageID = LabelLanguage.of(tagList: recipe.nameTagList).id
        choices.codePage = recipe.codePage
        choices.routable = recipe.routable
        choices.healRoadEnds = recipe.healRoadEnds
        choices.searchIndex = recipe.searchIndex
        choices.splitNameIndex = recipe.splitNameIndex
        choices.houseNumbers = recipe.houseNumbers
        choices.generateSea = recipe.generateSea
        choices.zoomPlanID = recipe.zoomPlan.isBuiltin ? "" : recipe.zoomPlan.id
        choices.productName = recipe.productName
        choices.descriptions = recipe.descriptions.rawValue
        choices.customPOIs = recipe.customPOIs
        choices.hiddenFeatures = recipe.hidden.sorted()
        choices.splitMode = recipe.splitMode.settingsID
        choices.parts = max(1, recipe.splitMode.fileCount)
        choices.format = recipe.format.rawValue
        choices.theme = recipe.theme.rawValue
        choices.shapeOverlap = recipe.shapeOverlap
        choices.landOverlap = recipe.landOverlap
        return choices
    }

    /// The regions, the family id, the output folder and the tile count stay.
    /// - Parameters:
    ///   - style: nil until the named style is found; the current one stays.
    ///   - regionCodePage: for a profile without a code page.
    static func apply(
        _ choices: BuildChoices,
        to recipe: inout BuildRecipe,
        style: MapStyle?,
        regionCodePage: Int,
        plans: [ZoomPlan]
    ) {
        if let style { recipe.style = style }
        recipe.contours = choices.contours
        recipe.contourInterval = choices.contourInterval
        recipe.demLayer = choices.demLayer
        recipe.fixSummits = choices.fixSummits
        recipe.demSources = DEMSourceList(choices.demSources).text
        recipe.levels = choices.levels
        recipe.zoomPlan = choices.zoomPlan(among: plans)
        recipe.nameTagList =
            LabelLanguage.all.first { $0.id == choices.labelLanguageID }?.tagList ?? ""
        recipe.codePage = choices.codePage != 0 ? choices.codePage : regionCodePage
        recipe.productName = choices.productName
        recipe.routable = choices.routable
        recipe.healRoadEnds = choices.healRoadEnds
        recipe.searchIndex = choices.searchIndex
        recipe.splitNameIndex = choices.splitNameIndex
        recipe.houseNumbers = choices.houseNumbers
        recipe.generateSea = choices.generateSea
        recipe.descriptions = DescriptionCarrier(rawValue: choices.descriptions) ?? .off
        recipe.customPOIs = choices.customPOIs
        recipe.hidden = Set(choices.hiddenFeatures)
        recipe.splitMode = SplitMode(settingsID: choices.splitMode, count: choices.parts)
        recipe.format = OutputFormat(rawValue: choices.format) ?? .img
        recipe.theme = TypTheme(rawValue: choices.theme) ?? .all
        recipe.shapeOverlap = BuildChoices.sane(choices.shapeOverlap)
        recipe.landOverlap = min(BuildChoices.sane(choices.landOverlap), recipe.shapeOverlap)
    }

    /// Whether the recipe equals the result of `choices` now, as a profile may have a deleted plan
    /// or a value of another version of kmap.
    /// - Parameter askedStyleID: differs from the style of the recipe until a borrowed TYP is
    ///   found.
    static func match(
        _ recipe: BuildRecipe,
        _ choices: BuildChoices,
        regionCodePage: Int,
        askedStyleID: String,
        plans: [ZoomPlan]
    ) -> Bool {
        guard askedStyleID == choices.styleID else { return false }
        var applied = recipe
        apply(choices, to: &applied, style: nil, regionCodePage: regionCodePage, plans: plans)
        return of(recipe) == of(applied)
    }
}
