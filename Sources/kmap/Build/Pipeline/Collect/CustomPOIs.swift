import Foundation

/// A Garmin Custom POI file of every object with an OSM description, which the map has no field
/// for.
struct CustomPOIs: BuildStep {
    let context: BuildContext

    func write(to directory: URL) {
        let pins = ExtractPins(workDirectory: workDirectory)
        let extracts = recipe.regions.compactMap { region -> URL? in
            let extract = pins.held(Paths.cachedExtract(forRegion: region.id))
            if FileTools.exists(extract) { return extract }
            log.warn("no custom POIs for \(region.name): the extract is not in the cache")
            return nil
        }
        guard !extracts.isEmpty else { return }
        let destination = directory.appendingPathComponent("\(recipe.areaSlug).gpi")

        log.step("writing custom POIs with descriptions")
        var gpi = MakeGPI(sources: extracts, destination: destination)
        gpi.codePage = recipe.codePage
        gpi.category = recipe.seriesName
        gpi.language = recipe.speaksRussian ? "ru" : "en"
        gpi.nameOrder = recipe.nameOrder
        gpi.hidden = HiddenTags(recipe.hidden.flatMap { HideableFeatures.feature(id: $0)?.tags ?? [] })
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
