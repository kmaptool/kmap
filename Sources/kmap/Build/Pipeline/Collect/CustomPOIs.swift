import Foundation

/// A Garmin Custom POI file of every object with an OSM description, which the map has no field
/// for.
struct CustomPOIs: BuildStep {
    let context: BuildContext

    func write(to directory: URL) {
        let pins = ExtractPins(workDirectory: workDirectory)
        let extracts = recipe.regions.map { region in
            let cached = Paths.cachedExtract(forRegion: region.id)
            let pinned = pins.url(of: cached)
            return FileTools.exists(pinned) ? pinned : cached
        }
        .filter(FileTools.exists)
        guard !extracts.isEmpty else { return }
        let destination = directory.appendingPathComponent("\(recipe.areaSlug).gpi")

        log.step("writing custom POIs with descriptions")
        var gpi = MakeGPI(sources: extracts, destination: destination)
        // Or the labels come out as `?`.
        gpi.codepage = recipe.codePage == CodePage.utf8 ? "utf8" : "cp\(recipe.codePage)"
        gpi.category = recipe.seriesName
        gpi.prefer = recipe.speaksRussian ? "ru" : "en"
        gpi.exclude = recipe.hidden.compactMap { HideableFeatures.feature(id: $0)?.tag }.sorted()
        gpi.shouldStop = control.stopAsked

        do {
            let report = try gpi.run()
            log.append(
                "\(report.written) described POI(s): \(report.fromNodes) from nodes,"
                    + " \(report.fromAreas) from areas, \(report.uninformative) dropped"
                    + " as uninformative"
            )
            log.ok("→ \(Paths.display(destination))  \(Fmt.bytes(FileTools.size(of: destination)))")
        } catch is CancellationError {
            log.warn("custom POIs left out: the build was stopped once its maps were in place")
        } catch {
            log.warn("custom POIs could not be written: \(ErrorWords.of(error))")
        }
    }
}
