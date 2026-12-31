import Foundation

@MainActor
struct RecipeFieldValue {
    let form: RecipeForm
    /// Whether there are zoom plans besides the built-in ones.
    let hasOwnPlans: Bool
    let width: Int

    private var recipe: BuildRecipe { form.recipe }

    private var parts: String {
        let count = recipe.splitMode.fileCount
        guard form.mode == .build else { return tn("%d file(s)", count) }
        let names = recipe.names.parts(count: count, axis: SplitAxis.best(for: recipe.coverage))
        return "\(count) · \(names.joined(separator: ", "))"
    }

    func text(_ field: RecipeField) -> String {
        if form.isInert(field) { return "—" }
        if let entry = form.entry, entry.field == field {
            let count = field == .productName ? "  \(entry.text.count)/\(ProductName.limit)" : ""
            return DraftLine.value(entry.text, width: max(0, width - count.count)) + count
        }
        let value = value(field), note = note(field)
        return note.isEmpty ? value : value + "  ·  " + note
    }

    /// - Returns: nil for the default style.
    func style(_ field: RecipeField, theme: Theme) -> Style? {
        if field == .profile {
            let isModified = form.isModified
            return Style(fg: isModified ? theme.warn : theme.strong, bg: theme.appBg, bold: !isModified)
        }
        if form.isInert(field) { return Style(fg: theme.faint, bg: theme.appBg) }
        return isOn(field).map { Style(fg: $0 ? theme.ok : theme.faint, bg: theme.appBg) }
    }

    /// - Returns: nil for a row without on and off.
    private func isOn(_ field: RecipeField) -> Bool? {
        switch field {
        case .contours: recipe.contours
        case .dem: recipe.demLayer
        case .fixSummits: recipe.fixSummits
        case .routable: recipe.routable
        case .healRoads: recipe.healRoadEnds
        case .index: recipe.searchIndex
        case .houseNumbers: recipe.houseNumbers
        case .sea: recipe.generateSea
        case .customPOIs: recipe.customPOIs
        case .descriptions: recipe.descriptions != .off
        default: nil
        }
    }

    private func value(_ field: RecipeField) -> String {
        switch field {
        case .profile: form.currentProfile?.name ?? "—"
        case .style: form.styles.missingID.map { t("%@ not found — pick a style", $0) } ?? recipe.style.name
        case .interval: t("%d m", recipe.contourInterval)
        case .demSource: recipe.demSources
        case .zoomPlan: RecipeLabel.plan(recipe.zoomPlan)
        case .language: LabelLanguage.of(tagList: recipe.nameTagList).name
        case .codePage: RecipeLabel.codePage(recipe.codePage)
        case .productName: recipe.names.product
        case .familyID: "\(recipe.familyID)"
        case .theme: RecipeLabel.theme(recipe.theme)
        case .overlap: RecipeLabel.overlap(recipe.shapeOverlap)
        case .landOverlap: RecipeLabel.overlap(recipe.landOverlap)
        case .descriptions: recipe.descriptions.label
        case .hide:
            recipe.hidden.isEmpty
                ? t("nothing — ⏎ to choose")
                : HideableFeatures.all.filter { recipe.hidden.contains($0.id) }.map(\.localizedName)
                    .joined(separator: ", ")
        case .format: recipe.format.label
        case .splitMode: recipe.splitMode.label
        case .parts: parts
        case .output: PathText.display(recipe.outputDirectory)
        case .contours, .dem, .fixSummits, .routable, .healRoads, .index, .houseNumbers, .sea, .customPOIs:
            isOn(field) == true ? t("on") : t("off")
        case .build, .save: ""
        }
    }

    /// An explanation after the value, where it needs one.
    private func note(_ field: RecipeField) -> String {
        switch field {
        case .profile: form.isModified ? t("changed for this map only") : ""
        case .fixSummits:
            recipe.fixSummits
                ? t("a summit's cell is lifted to its OSM height") : t("the relief is used exactly as measured")
        case .zoomPlan where !recipe.zoomPlan.movesAnything: hasOwnPlans ? t("as it comes") : t("⏎ to make another")
        case .familyID: t("tiles from %d", recipe.mapIDBase)
        case .healRoads:
            recipe.healRoadEnds
                ? t("joins ends within %d m that block a route", Int(recipe.healRadius))
                : t("the data is used exactly as OSM has it")
        case .theme where recipe.theme == .day:
            t("the day colours at any hour, for a receiver that draws night wrongly")
        case .theme where recipe.theme == .night: t("the night colours at any hour")
        case .customPOIs where recipe.customPOIs:
            form.mode == .build ? t("%@.gpi alongside the map", recipe.areaSlug) : t("a .gpi alongside the map")
        case .format: recipe.format.note
        default: ""
        }
    }
}
