import Foundation

/// The help of the selected row.
@MainActor
struct RecipeFieldHelp {
    let form: RecipeForm
    let theme: Theme

    private var recipe: BuildRecipe { form.recipe }

    private var zoomPlan: [(text: String, tone: Color)] {
        let moved = recipe.zoomPlan.windows.count
        return [(recipe.levels.note, theme.faint), (recipe.levels.levels, theme.dim)]
            + (recipe.zoomPlan.movesAnything ? [(tn("%d family(ies) moved", moved), theme.ok)] : [])
            + [(t("edit these on the Zoom plans screen"), theme.faint)]
    }

    private var roadRepair: [(text: String, tone: Color)] {
        let what = t(
            "Two roads can meet on screen without sharing a point — to the router "
                + "that is a dead end. kmap joins forgotten road ends closer than %d m, "
                + "and only where there is no way round at all.",
            Int(recipe.healRadius)
        )
        let limits = t(
            "It never joins through a building, a fence or a hedge: whether a plot "
                + "can be crossed is OSM's to say. Where the gap crosses a kerb or a "
                + "step, kmap adds a thin dotted line, and the map shows that the gap "
                + "was mended for you."
        )
        return [(what, theme.faint), (limits, theme.dim)]
    }

    private var customPOIs: [(text: String, tone: Color)] {
        let what = t(
            "A .gpi beside the map, holding every object that has an OSM description. "
                + "The only Garmin format with a real description field."
        )
        let how = t("Copy it to Garmin/POI on the device; it opens under Custom POIs.")
        return [(what, theme.faint), (how, theme.dim)]
    }

    private var mapName: [(text: String, tone: Color)] {
        var lines: [(text: String, tone: Color)] = []
        // A profile has no family id and no date.
        if form.mode == .build {
            let file = recipe.format == .gmap ? recipe.names.gmap : recipe.names.file()
            lines = [(t("on the device: %@", recipe.names.title), theme.text), (t("file: %@", file), theme.dim)]
        }
        let rule = t(
            "Up to %d characters: Latin letters, digits, spaces and %@. Default: %@.",
            ProductName.limit,
            ProductName.spacedSigns,
            ProductName.byDefault
        )
        lines.append((rule, theme.faint))
        lines.append((t("The regions and the kmap version are listed under Map Info."), theme.faint))
        return lines
    }

    /// - Returns: empty where the value needs no help.
    func lines(_ field: RecipeField) -> [(text: String, tone: Color)] {
        switch field {
        case .profile:
            guard let profile = form.currentProfile else { return [] }
            return [(profile.name, theme.text), (t("a saved set of the choices on this screen"), theme.faint)]
        case .style:
            // The id of the TYP, not of the map.
            return [(t(recipe.style.summary), theme.faint), (t("TYP family %d", recipe.style.familyID), theme.dim)]
        case .zoomPlan: return zoomPlan
        case .healRoads: return roadRepair
        case .customPOIs: return customPOIs
        case .descriptions:
            guard recipe.descriptions != .off else { return [] }
            let inName = t("OSM description text is appended to the object's own name.")
            let apart = t("OSM description text is shown when an object is opened, never on the map.")
            return [(recipe.descriptions == .inName ? inName : apart, theme.faint)]
        case .productName: return mapName
        case .hide:
            guard !recipe.hidden.isEmpty else { return [] }
            let names = recipe.hidden.compactMap { HideableFeatures.feature(id: $0)?.localizedName }
            return [(names.sorted().joined(separator: ", "), theme.faint)]
        default: return []
        }
    }
}
