import Foundation

struct MapOptions {
    let recipe: BuildRecipe
    let copyright: URL?

    /// Mid-gap: west of it the overview reads longitudes 360 deg further east, over the seam.
    static func overviewWrap(tiles: [BBox]) -> [String] {
        guard let gap = LongitudeCircle.gapInside(tiles.map { ($0.minLon, $0.maxLon) }) else { return [] }
        return ["--x-overview-wrap=\(MapUnits.of((gap.west + gap.east) / 2))"]
    }

    /// Equal for the compile and the card file, or the device reads 2 products. Without the code
    /// page the TYP loses non-ASCII labels.
    func identity(areaName: String) -> [String] {
        [
            "--family-id=\(recipe.familyID)",
            "--product-id=1",
            "--product-version=\(recipe.productVersion)",
            "--family-name=\(recipe.familyName)",
            "--series-name=\(recipe.seriesName)",
            "--area-name=\(areaName)",
            "--description=\(recipe.headerDescription)",
            "--code-page=\(recipe.codePage)"
        ]
    }

    func index() -> [String] {
        guard recipe.searchIndex else { return [] }
        var options = ["--index", "--poi-address"]
        if recipe.splitNameIndex {
            options.append("--split-name-index")
        }

        // Most of the index, and nobody searches them by name.
        options.append("--poi-excl-index=0x2f12,0x6605,0x2f17")
        options.append("--location-autofill=is_in,nearest")
        if FileTools.exists(Paths.boundsData) {
            options.append("--bounds=\(Paths.boundsData.path)")
        }
        return options
    }

    func credits() -> [String] {
        copyright.map { ["--copyright-file=\($0.path)"] } ?? []
    }
}
