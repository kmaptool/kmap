/// The lines under Map Info. Only BaseCamp shows the first one. Plain ASCII: a label is cut at the first
/// character outside its 6-bit alphabet.
enum MapCredits {
    /// - Parameter used: the sources of the elevation cells, best first. Those of the recipe for none.
    static func lines(for recipe: BuildRecipe, demSourcesUsed used: [String] = []) -> [String] {
        // $LONGDATE$ of mkgmap is written in the Java locale, which may not fit the label alphabet.
        var lines = [
            "kmap \(Version.number), mkgmap $MKGMAP_VERSION$, built \(recipe.dateStamp)",
            // Required by OSM.
            "(c) OpenStreetMap contributors, ODbL",
            "Built by kmap \(Version.number), \(recipe.dateStamp)",
            recipe.names.regionsLine
        ]
        if recipe.needsElevationData {
            let sources = used.isEmpty ? DEMSourceList(recipe.demSources).ids : used
            lines.append(
                "Elevation: \(sources.joined(separator: " "))"
                    + (recipe.contours ? ", contours \(recipe.contourInterval) m" : "")
            )
            for source in DEMSources.all where sources.contains(source.sourceID) {
                for line in source.credits where !lines.contains(line) { lines.append(line) }
            }
        }
        // The licence of a borrowed look is about the map, so the credit is in it.
        if let shipped = ShippedPalette.with(id: recipe.style.id), !shipped.credit.isEmpty {
            lines.append(shipped.credit)
        }
        return lines
    }
}
