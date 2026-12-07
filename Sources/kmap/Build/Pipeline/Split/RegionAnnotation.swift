import Foundation

/// A failed pass costs its work, not the build.
struct RegionAnnotation: BuildStep {
    let context: BuildContext
    let scope: AnnotateScope
    let extract: URL
    let index: Int
    let alone: Bool
    let contours: Task<[URL], Error>?
    /// Opens with the elevation folders once their tiles are on disk.
    let terrain: Gate<[URL]>
    let progress: ProgressReport

    func run() async throws -> [String] {
        // Without a scan there is nothing to do while the contours are traced.
        let ready = scope.scansFeatures ? [] : try await traced()
        guard scope.scansFeatures || !ready.isEmpty || scope.cleansLabels || scope.marksFerrataEnds
        else { return [extract.path] }

        let annotated = workDirectory.appendingPathComponent("annotated\(alone ? "" : "-\(index)").osm.pbf")
        FileTools.removeIfPresent(annotated)
        if alone, let title = scope.title(foldsContours: !ready.isEmpty) { log.step(title) }
        do {
            let pass = pass(to: annotated, contours: ready)
            if scope.scansFeatures {
                _ = try await pass.run(contoursReady: { try await traced() }, log: { say($0) })
            } else {
                _ = try pass.run { say($0) }
            }
        } catch {
            try control.rethrowIfCancelled(error)
            // A full disk fails the build rather than give a map without repairs.
            if FileTools.isOutOfSpace(error) { throw error }
            return try await bare("annotation failed (\(ErrorWords.of(error))) — building without it")
        }
        guard FileTools.size(of: annotated) > 0 else {
            return try await bare("annotation produced nothing — building without the barrier split")
        }
        return [annotated.path]
    }

    private func pass(to annotated: URL, contours: [URL]) -> AnnotatePass {
        var pass = AnnotatePass(source: extract, destination: annotated)
        pass.shouldStop = control.stopAsked
        pass.progress = progress
        pass.contours = contours
        pass.markDuplicateVenues = true
        pass.dropDuplicateDescriptions = recipe.descriptions != .off
        pass.cleanLabels = scope.cleansLabels
        pass.keepsJoiners = recipe.codePage == CodePage.arabic
        let names = recipe.effectiveNameTagList.split(separator: ",").map(String.init)
        pass.nameOrder = names.isEmpty ? ["name"] : names
        pass.codePage = recipe.codePage
        guard scope.repairsRoads else { return pass }
        pass.repairRadius = recipe.healRadius
        // By a link of its own, not a shared node. A building or a fence is never crossed.
        pass.bridgeObstacles = true
        pass.language = recipe.speaksRussian ? "ru" : "en"
        // The DEM tells a slope from a face. The layer's tiles, so a first build and a later one
        // repair alike.
        pass.demReady = { await terrain.value }
        pass.demAtHand = { terrain.opened }
        // Waiting only once nothing else of the extract is read.
        pass.onHeld = { [board] held in
            if held { board.beginWaiting(.split) } else { board.endWaiting(.split) }
        }
        // A range per region, or the ids collide in the splitter.
        pass.inventedIDBase = (1 << 40) + Int64(index) << 32
        return pass
    }

    /// The extract as it is, the contours beside it. A failed elevation fails the build here.
    private func bare(_ reason: String) async throws -> [String] {
        let contours = try await traced()
        log.warn(reason)
        return [extract.path] + contours.map(\.path)
    }

    private func traced() async throws -> [URL] {
        guard let contours else { return [] }
        return try await board.waiting(.split) { try await contours.value }
    }

    private func say(_ line: String) {
        let line = (alone ? "" : "region \(index + 1): ") + line
        log.append(line)
        board.detail(.split, line)
    }
}
