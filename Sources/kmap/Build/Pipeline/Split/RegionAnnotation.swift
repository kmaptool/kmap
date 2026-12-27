import Foundation

/// The pass over the extract of a region. A failed one costs its work, not the build.
struct RegionAnnotation: BuildStep {
    let context: BuildContext
    let scope: AnnotateScope
    let extract: URL
    let index: Int
    let alone: Bool
    let contours: Task<[URL], Error>?
    /// Opens with the elevation folders once their tiles are on disk.
    let terrain: Gate<[URL]>
    /// By region, nil where there is none. For the road repair.
    let outlines: [RegionOutline?]
    let relay: RepairRelay
    let progress: ProgressReport

    private var annotated: URL {
        workDirectory.appendingPathComponent("annotated\(alone ? "" : "-\(index)").osm.pbf")
    }

    /// What there is to change. Nil after a failure.
    func scan() async throws -> AnnotateScanResults? {
        var repairs = RegionRepairs()
        defer { relay.finish(index, with: repairs) }
        FileTools.removeIfPresent(annotated)
        if alone { log.step(scope.title) }
        let pass = pass()
        let scanned = try await attempt { try await Blocking.run { try pass.scan { say($0) } } }
        if let scanned { repairs = scanned.repair.handedOn }
        return scanned
    }

    /// - Parameter scanned: nil leaves the extract as it is.
    /// - Returns: the files for the splitter.
    func write(_ scanned: AnnotateScanResults?) async throws -> [String] {
        // A failed elevation fails the build here.
        let contours = try await traced()
        let asItIs = [extract.path] + contours.map(\.path)
        guard let scanned else { return asItIs }
        var pass = pass()
        pass.contours = contours
        guard try await attempt({ [pass] in try await Blocking.run { try pass.write(scanned) { say($0) } } }) != nil
        else { return asItIs }
        guard FileTools.size(of: annotated) > 0 else {
            log.warn("annotation produced nothing — building without the barrier split")
            return asItIs
        }
        return [annotated.path]
    }

    private func attempt<Made>(_ work: () async throws -> Made) async throws -> Made? {
        do {
            return try await work()
        } catch {
            try control.rethrowIfFinal(error)
            log.warn("annotation failed (\(ErrorWords.of(error))) — building without it")
            return nil
        }
    }

    private func pass() -> AnnotatePass {
        var pass = AnnotatePass(source: extract, destination: annotated)
        pass.shouldStop = control.stopAsked
        pass.progress = progress
        pass.markDuplicateVenues = true
        pass.labels = LabelRules(
            dropsRepeatedDescriptions: recipe.descriptions != .off,
            cleans: scope.cleansLabels,
            // Its script has the zero-width joiners.
            keepsJoiners: recipe.codePage == CodePage.arabic,
            nameOrder: recipe.nameOrder,
            descriptionOrder: recipe.descriptions == .off
                ? [] : DescriptionKeys.order(language: recipe.speaksRussian ? "ru" : "en"),
            codePage: recipe.codePage
        )
        guard scope.repairsRoads else { return pass }
        pass.repair = RepairScanOptions(
            radius: recipe.healRadius,
            bridgesObstacles: true,
            // The tiles of the layer, so a first build and a later one repair alike.
            terrain: .awaited(terrain),
            outline: outlines[index],
            earlier: relay.before(index),
            hasNext: relay.hasNext(index),
            inventedIDs: InventedIDs.slice(ofRegion: index)
        )
        pass.language = recipe.speaksRussian ? "ru" : "en"
        // Waiting only once nothing else of the extract is read.
        pass.onHeld = { [board] held in
            if held { board.beginWaiting(.split) } else { board.endWaiting(.split) }
        }
        return pass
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
