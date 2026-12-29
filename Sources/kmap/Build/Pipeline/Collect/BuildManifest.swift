import Foundation

struct BuildManifest {
    static let name = "build-info.txt"

    let recipe: BuildRecipe
    let outputs: [BuildOutput]

    var text: String {
        var lines: [String] = [
            "name          \(recipe.names.title)",
            "region        \(recipe.names.regions)  [\(recipe.regions.map(\.id).joined(separator: ", "))]",
            "bounds        \(recipe.coverage.display)",
            "built         \(Fmt.timestamp(recipe.startedOn))",
            "style         \(recipe.style.name)",
            "family id     \(recipe.familyID)   (tile ids from \(recipe.mapIDBase))",
            "version       \(recipe.names.versionLabel)   (the build month)",
            "code page     \(recipe.codePage)",
            "levels        \(recipe.levels.levels)",
            "overview      \(recipe.levels.overviewLevels)",
            "contours      \(recipe.contours ? "\(recipe.contourInterval) m" : "off")",
            "DEM layer     \(recipe.demLayer ? "on" : "off")",
            "summits       \(recipe.demLayer && recipe.fixSummits ? "lifted to OSM heights" : "as measured")",
            "elevation     \(recipe.needsElevationData ? recipe.demSources : "—")",
            "routable      \(recipe.routable)",
            "search index  \(recipe.searchIndex)",
            "house numbers \(recipe.writesHouseNumbers ? "on — address search" : "off")",
            "descriptions  \(recipe.descriptions == .off ? "off" : recipe.descriptions.label)",
            "custom POIs   \(recipe.customPOIs ? "on" : "off")",
            "format        \(recipe.format.rawValue)",
            "files"
        ]
        for output in outputs {
            lines.append("              \(output.name)  \(Fmt.bytes(output.size))")
        }
        if let typ = recipe.style.typURL {
            lines.append("TYP           \(typ.path)")
        }
        lines.append("")
        if recipe.format.writesCardFiles {
            lines.append("Copy the .img files to the Garmin folder on the device or its SD card.")
        }
        if recipe.format.writesGmap {
            lines.append(
                "Put the .gmap folder where BaseCamp looks for installed maps and start it again:"
                    + " ~/Library/Application Support/Garmin/Maps on macOS (or open the folder"
                    + " with Garmin MapManager), %ProgramData%\\Garmin\\Maps on Windows."
                    + " No device is needed."
            )
        }
        return lines.joined(separator: "\n")
    }
}
