import Foundation

struct RecipeSummary: BuildStep {
    let context: BuildContext

    func run() {
        log.append("region:  \(recipe.names.regions)  [\(recipe.regions.map(\.id).joined(separator: ", "))]")
        log.append("bbox:    \(recipe.coverage.display)")
        log.append(
            "style:   \(recipe.style.name) · code page \(recipe.codePage)"
                + (recipe.effectiveNameTagList.isEmpty ? "" : " · labels \(recipe.effectiveNameTagList)")
        )
        if recipe.codePage == CodePage.westernEuropean, recipe.coverage.isValid,
            recipe.coverage.minLon > CodePage.cyrillicMeridian
        {
            log.warn(
                "code page 1252 cannot hold Cyrillic — names would be transliterated to Latin."
                    + " Set 1251 if this region's names are in Cyrillic."
            )
        }
        if recipe.customPOIs, !CodePage.hasTable(recipe.codePage) {
            log.warn("no custom POIs: code page \(recipe.codePage) is not supported in .gpi files")
        }
        log.append("product: \(recipe.names.title) · tiles from \(recipe.mapIDBase)")
        log.append(
            "options: contours=\(recipe.contours ? "\(recipe.contourInterval) m" : "off")"
                + "  dem=\(recipe.demLayer ? "on" : "off")"
                + "  routable=\(recipe.routable)  index=\(recipe.searchIndex)"
        )
        if recipe.houseNumbers, !recipe.searchIndex {
            log.append("house numbers left out: they are found only through the search index, which is off")
        }
        log.append("levels:  \(recipe.levels.name) — \(recipe.levels.levels)")
        log.append("work:    \(PathText.display(workDirectory))")
        log.append("output:  \(recipe.splitMode.label) → \(PathText.display(recipe.outputFolder.free()))")
    }
}
