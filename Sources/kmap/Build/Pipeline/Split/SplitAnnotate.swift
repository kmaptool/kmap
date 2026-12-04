import Foundation

/// What mkgmap's rules cannot do, done to every extract before the split: barriers told by the way
/// they stand on, road ends repaired, contours folded in.
extension BuildPipeline {
    /// The TYP has an icon for it, or a person aimed the rule at another.
    private var drawsFerrataEnds: Bool {
        if paletteSource()?.section(.point, FerrataEndPass.code) != nil { return true }
        guard let points = recipe.style.styleDirectory?.appendingPathComponent("points"),
            let text = try? String(contentsOf: points, encoding: .utf8)
        else { return false }
        return text.components(separatedBy: "\n").contains {
            $0.hasPrefix(FerrataEndPass.head) && $0.contains(RuleReassignment.mark)
        }
    }

    private var annotatesFeatures: Bool {
        recipe.needsBarrierContext || recipe.descriptions != .off || (recipe.healRoadEnds && recipe.routable)
    }

    /// As many at once as memory allows. The contours go into the first region.
    func annotateExtracts(
        _ extracts: [URL],
        contoursTask: Task<[URL], Error>,
        terrain: Gate<[URL]>,
        report: ProgressReport
    ) async throws -> [String] {
        if extracts.count > 1, let step = annotateStep(foldsContours: recipe.contours) {
            log.step(step + " — \(extracts.count) region(s) at once")
        }
        // A pass holds about 14x the size of its extract.
        let largest = extracts.map { FileTools.size(of: $0) }.max() ?? 0
        let atOnce = Machine.lanes(3, holdingEach: Double(largest) * 14 / 1_073_741_824)
        if atOnce < min(3, extracts.count) {
            log.append(
                "\(Machine.memoryGB) GB of memory — annotating"
                    + " \(atOnce == 1 ? "one region" : "\(atOnce) regions") at a time"
            )
        }
        // Not returned through the group: see `ExtractLocator.newestAnswering`.
        let results = Locked([[String]](repeating: [], count: extracts.count))
        let reported = ParallelProgress(
            weights: extracts.indices.map { annotates(region: $0) ? Double(FileTools.size(of: extracts[$0])) : 0 },
            into: report
        )
        try await withThrowingTaskGroup(of: Void.self) { group in
            var next = 0
            var running = 0
            func launch(_ index: Int) {
                let extract = extracts[index]
                // Its scan overlaps with the tracer.
                let contours: (@Sendable () async throws -> [URL])?
                if index == 0 {
                    contours = { [board] in
                        try await board.waiting(.split) {
                            try await contoursTask.value
                        }
                    }
                } else {
                    contours = nil
                }
                // The stage reads as waiting only when every region does. Ended once the next
                // region has the lane, so the count never dips.
                board.beginLane(.split)
                let progress = reported.piece(index)
                group.addTask { [weak self] in
                    guard let self else { return }
                    let files = try await self.annotateBarriersIfNeeded(
                        extract,
                        contoursReady: contours,
                        terrain: terrain,
                        suffix: extracts.count > 1 ? "-\(index)" : "",
                        regionIndex: index,
                        progress: progress
                    )
                    progress(1)
                    results.withLock { $0[index] = files }
                }
                next += 1
                running += 1
            }
            while next < extracts.count && running < atOnce { launch(next) }
            // A region that throws ends the split, and the lanes with it.
            defer { for _ in 0..<running { board.endLane(.split) } }
            while running > 0 {
                try await group.next()
                running -= 1
                if next < extracts.count { launch(next) }
                board.endLane(.split)
            }
        }
        return results.withLock { $0 }.flatMap { $0 }
    }

    /// Whether region `index` runs the pass.
    func annotates(region index: Int) -> Bool {
        annotatesFeatures || recipe.codePage != CodePage.utf8 || drawsFerrataEnds || (index == 0 && recipe.contours)
    }

    /// What the annotate step says it does; nil where it has nothing to do.
    func annotateStep(foldsContours: Bool) -> String? {
        if recipe.healRoadEnds && recipe.routable {
            return "classifying barriers, and repairing road ends OSM left short"
        }
        if recipe.needsBarrierContext {
            return "classifying barriers, and tidying descriptions"
        }
        if recipe.descriptions != .off {
            return "removing descriptions that only repeat the name"
        }
        if foldsContours { return "folding the contours in" }
        if recipe.codePage != CodePage.utf8 { return "taking out of labels what the code page lacks" }
        return drawsFerrataEnds ? "marking the ends of via ferratas" : nil
    }

    /// - Returns: the files the splitter should read.
    private func annotateBarriersIfNeeded(
        _ extract: URL,
        contoursReady: (@Sendable () async throws -> [URL])? = nil,
        terrain: Gate<[URL]>,
        suffix: String = "",
        regionIndex: Int = 0,
        progress: ProgressReport
    ) async throws -> [String] {
        let dropDuplicates = recipe.descriptions != .off
        let heal = recipe.healRoadEnds && recipe.routable
        let features = annotatesFeatures
        let cleans = recipe.codePage != CodePage.utf8
        // The pass only folds in contours, cleans labels and marks ferrata ends: no scan to
        // overlap.
        var contours: [URL] = []
        if !features {
            contours = try await contoursReady?() ?? []
            guard !contours.isEmpty || cleans || drawsFerrataEnds
            else { return [extract.path] }
        }

        let annotated = workDirectory.appendingPathComponent("annotated\(suffix).osm.pbf")
        FileTools.removeIfPresent(annotated)
        // The caller announced the step for several regions.
        if suffix.isEmpty {
            if let step = annotateStep(foldsContours: !contours.isEmpty) { log.step(step) }
        }

        var pass = AnnotatePass(source: extract, destination: annotated)
        pass.shouldStop = stopAsked
        pass.progress = progress
        pass.contours = contours
        pass.markDuplicateVenues = true
        pass.dropDuplicateDescriptions = dropDuplicates
        pass.cleanLabels = cleans
        pass.keepsJoiners = recipe.codePage == CodePage.arabic
        let list = recipe.effectiveNameTagList.split(separator: ",").map(String.init)
        pass.nameOrder = list.isEmpty ? ["name"] : list
        pass.codePage = recipe.codePage
        if heal {
            pass.repairRadius = recipe.healRadius
            // By a link of its own, not a shared node. A building or a fence is never crossed.
            pass.bridgeObstacles = true
            pass.language = recipe.speaksRussian ? "ru" : "en"
            // The DEM tells a slope from a face. The tiles of the layer, so a first build and a
            // later one repair alike.
            pass.demReady = { await terrain.value }
            pass.demAtHand = { terrain.opened }
            // Waiting only once nothing else of the extract is read.
            pass.onHeld = { [board] held in
                if held { board.beginWaiting(.split) } else { board.endWaiting(.split) }
            }
            // A range of its own per region, or the ids collide in the splitter.
            pass.inventedIDBase = (1 << 40) + Int64(regionIndex) << 32
        }

        let prefix = suffix.isEmpty ? "" : "region \(regionIndex + 1): "
        do {
            if features {
                // The scans start now; the contours are awaited where the folding begins.
                _ = try await pass.run(contoursReady: contoursReady ?? { [] }) {
                    self.log.append(prefix + $0)
                    self.detail(.split, prefix + $0)
                }
            } else {
                _ = try pass.run {
                    self.log.append(prefix + $0)
                    self.detail(.split, prefix + $0)
                }
            }
        } catch {
            try rethrowIfCancelled(error)
            // A full disk fails the build rather than a map without its repairs.
            if FileTools.isOutOfSpace(error) { throw error }
            // The elevation may have failed, which fails the build.
            let fallback = try await contoursReady?() ?? contours
            log.warn("annotation failed (\(ErrorWords.of(error))) — building without it")
            return [extract.path] + fallback.map(\.path)
        }
        guard FileTools.exists(annotated), FileTools.size(of: annotated) > 0 else {
            log.warn("annotation produced nothing — building without the barrier split")
            // The pass would have folded them in.
            let fallback = try await contoursReady?() ?? contours
            return [extract.path] + fallback.map(\.path)
        }
        return [annotated.path]
    }
}
