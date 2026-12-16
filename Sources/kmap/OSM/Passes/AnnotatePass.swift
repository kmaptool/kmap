import Foundation

/// Prepares an extract for mkgmap: tags the barriers with the kind of their way, drops repeated
/// descriptions, marks repeated venues and repairs road ends.
struct AnnotatePass {
    var source: URL
    var destination: URL
    /// Metres. 0 leaves the roads as they are.
    var repairRadius: Double = 0
    /// Closes a gap with an obstacle in it by a link.
    var bridgeObstacles = false
    /// Of the names of the repair links.
    var language = "en"
    var inventedIDs = InventedIDs.slice(ofRegion: 0)
    var dropDuplicateDescriptions = false
    /// Drops stress marks, zero-width marks and emoji from names: a device draws them as "?".
    var cleanLabels = false
    /// For the Arabic code page, which has the zero-width joiners.
    var keepsJoiners = false
    /// With `cleanLabels`: the name tags of mkgmap in order, and the code page of the map.
    var nameOrder: [String] = []
    var codePage = CodePage.westernEuropean
    var markDuplicateVenues = false
    /// Folders of .hgt tiles, the first one first.
    var dem: [URL] = []
    /// Awaited instead of `dem` before the planning, as the tiles are downloaded during the scans.
    var demReady: (@Sendable () async throws -> [URL])?
    /// The folders of `demReady` where they are ready, or nil.
    var demAtHand: (@Sendable () -> [URL]?)?
    /// True when only `demReady` is left to wait for, false after the wait.
    var onHeld: (@Sendable (Bool) -> Void)?
    /// Added to the output, as splitter cuts the contours of another file at the tiles.
    var contours: [URL] = []
    /// True ends the pass. The cancellation of a task is not seen on other threads.
    var shouldStop: @Sendable () -> Bool = { false }
    var progress = ProgressReport.silent

    private enum Step: Hashable, Sendable {
        case scans, rewrite
    }

    private enum RepairStep: Hashable, Sendable {
        case load, find, plan
    }

    /// Seconds on Germany; the scans run side by side.
    private static let repairSeconds = 47.1, venueSeconds = 23.1, barrierSeconds = 14.1
    private static let rewriteSeconds = 22.9
    private static let repairCourse = ProgressCourse<RepairStep>([(.load, 28.8), (.find, 6.8), (.plan, 11.5)])

    static func seconds(repairing: Bool, markingVenues: Bool) -> Double {
        scanSeconds(repairing: repairing, markingVenues: markingVenues) + rewriteSeconds
    }

    private static func scanSeconds(repairing: Bool, markingVenues: Bool) -> Double {
        max(barrierSeconds, repairing ? repairSeconds : 0, markingVenues ? venueSeconds : 0)
    }

    private var course: ProgressCourse<Step> {
        ProgressCourse([
            (.scans, Self.scanSeconds(repairing: repairRadius > 0, markingVenues: markDuplicateVenues)),
            (.rewrite, Self.rewriteSeconds)
        ])
    }

    @discardableResult
    func run(log: (String) -> Void) throws -> RewriteTally {
        try runScansThenWrite(contoursReady: nil, log: log)
    }

    /// Awaits the contours after the scans, which overlap with the tracing.
    func run(
        contoursReady: @escaping @Sendable () async throws -> [URL],
        log: @escaping @Sendable (String) -> Void
    ) async throws -> RewriteTally {
        let held = self
        return try await withCheckedThrowingContinuation { done in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let tally = try held.runScansThenWrite(
                        contoursReady: Self.blocking(contoursReady),
                        log: log
                    )
                    done.resume(returning: tally)
                } catch {
                    done.resume(throwing: error)
                }
            }
        }
    }

    /// Not for threads of the cooperative pool, which the wait would block.
    private static func blocking(
        _ answer: @escaping @Sendable () async throws -> [URL]
    ) -> () throws -> [URL] {
        {
            let gate = DispatchSemaphore(value: 0)
            let landed = Locked<Result<[URL], Error>>(.success([]))
            Task {
                let result: Result<[URL], Error>
                do { result = .success(try await answer()) } catch { result = .failure(error) }
                landed.withLock { $0 = result }
                gate.signal()
            }
            gate.wait()
            return try landed.withLock { $0 }.get()
        }
    }

    private func runScansThenWrite(
        contoursReady: (() throws -> [URL])?,
        log: (String) -> Void
    ) throws -> RewriteTally {
        // Before the scans, which read the whole extract.
        try RewriteTrouble.refuseOverwriting(source, contours, with: destination)
        var mark = Date()
        func took(_ what: String) {
            if let line = Measured.line(what, since: mark) { log(line) }
            mark = Date()
        }

        let scanned = runScans()
        if shouldStop() { throw CancellationError() }
        took("scanned the extract, three ways at once")
        if Measured.reported {
            for (what, seconds) in scanned.timings.slowestFirst {
                log(String(format: "    %@ %.1f s", what, seconds))
            }
        }
        // In a fixed order, whichever scan ended first.
        if let failure = scanned.repairFailure { throw failure }
        if let failure = scanned.barrierFailure { throw failure }
        if let failure = scanned.venueFailure { throw failure }
        for line in scanned.repairLines { log(line) }

        let contourFiles: [URL]
        if let contoursReady { contourFiles = try contoursReady() } else { contourFiles = contours }

        var rewriter = rewriter(for: scanned, contours: contourFiles)
        rewriter.progress = progress.part(.rewrite, of: course)
        let tally = try rewriter.write(to: destination)
        took("wrote the extract")

        report(tally, barriers: scanned.barriers, contourFiles: contourFiles, log: log)
        return tally
    }

    private struct ScanResults {
        var plan = RepairPlan()
        var network = RoadNetwork()
        var repairLines: [String] = []
        var repairFailure: Error?
        var barriers: [Int64: String] = [:]
        var ferrataEnds: Set<Int64> = []
        var barrierFailure: Error?
        var venues: Set<Int64> = []
        var venueFailure: Error?
        var timings = ScanTimings()
    }

    private func runScans() -> ScanResults {
        // A lock per scan, so that none waits for another.
        let timings = ScanTimings()

        let repair = Locked<Result<(RoadNetwork, RepairPlan, [String]), Error>?>(nil)
        let barriers = Locked<Result<(barriers: [Int64: String], ferrataEnds: Set<Int64>), Error>>(
            .success(([:], []))
        )
        let venues = Locked<Result<Set<Int64>, Error>>(.success([]))

        let scans = DispatchGroup()
        let pool = DispatchQueue.global(qos: .userInitiated)
        let count = 1 + (repairRadius > 0 ? 1 : 0) + (markDuplicateVenues ? 1 : 0)
        let idleness = Idleness(jobs: count) { [onHeld] in onHeld?($0) }
        let reported = ParallelProgress(slowestOf: count, into: progress.part(.scans, of: course))
        var lanes = (0..<count).makeIterator()
        if repairRadius > 0, let lane = lanes.next() {
            let report = reported.piece(lane)
            pool.async(group: scans) { [self] in
                defer { idleness.finished() }
                timings.timed("repairing road ends") {
                    let found = Result { try repairScan(timings: timings, idleness: idleness, progress: report) }
                    repair.withLock { $0 = found }
                }
            }
        }
        if let lane = lanes.next() {
            let report = reported.piece(lane)
            pool.async(group: scans) {
                defer { idleness.finished() }
                timings.timed("classifying barriers") {
                    let found = Result {
                        try BarrierScan.scan(self.source, shouldStop: self.shouldStop, progress: report)
                    }
                    barriers.withLock { $0 = found }
                }
            }
        }
        if markDuplicateVenues, let lane = lanes.next() {
            let report = reported.piece(lane)
            pool.async(group: scans) {
                defer { idleness.finished() }
                timings.timed("finding repeated venues") {
                    let found = Result {
                        try VenueScan.duplicates(in: self.source, shouldStop: self.shouldStop, progress: report)
                    }
                    venues.withLock { $0 = found }
                }
            }
        }
        scans.wait()

        return collected(repair: repair, barriers: barriers, venues: venues, timings: timings)
    }

    private func repairScan(
        timings: ScanTimings,
        idleness: Idleness,
        progress: ProgressReport
    ) throws -> (RoadNetwork, RepairPlan, [String]) {
        var step = Date()
        func part(_ what: String) {
            timings.note("  " + what, seconds: Date().timeIntervalSince(step))
            step = Date()
        }
        func report(_ step: RepairStep) -> ProgressReport { progress.part(step, of: Self.repairCourse) }
        let loaded = try RoadNetworkLoader(
            url: source,
            shouldStop: shouldStop,
            progress: report(.load),
            inventedIDs: inventedIDs
        )
        .load()
        part("read the road network")
        let (found, loose) = RoadRepair(network: loaded, limit: repairRadius, progress: report(.find))
            .candidates()
        part("found the loose ends")
        // Elevation that is ready, as on a rebuild, is not shown as a wait.
        let directories =
            try demReady.map { ready in
                if let now = demAtHand?() { return now }
                return try idleness.waiting { try Self.blocking(ready)() }
            } ?? dem
        let existing = directories.filter { FileManager.default.fileExists(atPath: $0.path) }
        let terrain = existing.isEmpty ? nil : Terrain(directories: existing)
        part("waited for the elevation")
        let made = RepairPlanner(
            network: loaded,
            terrain: terrain,
            bridging: bridgeObstacles,
            limit: repairRadius,
            inventedIDBase: loaded.freeID,
            progress: report(.plan)
        )
        .plan(found, loose: loose)
        progress(1)
        part("planned the repairs")

        return (loaded, made, Self.summary(of: made, found: found.count, radius: repairRadius))
    }

    private func rewriter(for scanned: ScanResults, contours contourFiles: [URL]) -> PBFRewriter {
        var rewriter = PBFRewriter(
            url: source,
            plan: scanned.plan,
            network: scanned.network,
            language: language
        )
        rewriter.barriers = scanned.barriers
        rewriter.ferrataEnds = scanned.ferrataEnds
        rewriter.labels = LabelRules(
            dropsRepeatedDescriptions: dropDuplicateDescriptions,
            cleans: cleanLabels,
            keepsJoiners: keepsJoiners,
            nameOrder: nameOrder,
            codePage: codePage
        )
        rewriter.contours = contourFiles
        rewriter.repeatedVenues = scanned.venues
        rewriter.shouldStop = shouldStop
        return rewriter
    }

    private func collected(
        repair: Locked<Result<(RoadNetwork, RepairPlan, [String]), Error>?>,
        barriers: Locked<Result<(barriers: [Int64: String], ferrataEnds: Set<Int64>), Error>>,
        venues: Locked<Result<Set<Int64>, Error>>,
        timings: ScanTimings
    ) -> ScanResults {
        var results = ScanResults()
        results.timings = timings
        switch repair.withLock({ $0 }) {
        case .success(let (network, plan, lines)):
            results.network = network
            results.plan = plan
            results.repairLines = lines
        case .failure(let error):
            results.repairFailure = error
        case nil:
            break
        }
        switch barriers.withLock({ $0 }) {
        case .success(let tagged):
            results.barriers = tagged.barriers
            results.ferrataEnds = tagged.ferrataEnds
        case .failure(let error): results.barrierFailure = error
        }
        switch venues.withLock({ $0 }) {
        case .success(let marked): results.venues = marked
        case .failure(let error): results.venueFailure = error
        }
        return results
    }

    private static func summary(of made: RepairPlan, found: Int, radius: Double) -> [String] {
        let joined =
            (made.counts[RepairPlanner.Verdict.joined] ?? 0)
            + made.counts.filter { $0.key.hasPrefix("bridged") || $0.key.hasPrefix("extended") }.values
            .reduce(0, +)
        var lines = [
            "joined \(joined) road end(s) no route could get through,"
                + " of \(found)" + String(format: " within %.1f m", radius)
        ]
        // Ties by name, as a dictionary has no order.
        for (reason, count) in made.counts.sorted(by: {
            ($0.value, $1.key) > ($1.value, $0.key)
        }) where reason != RepairPlanner.Verdict.joined {
            let label =
                reason.hasPrefix("bridged") || reason.hasPrefix("extended")
                ? reason : "left as mapped, " + reason
            lines.append("  \(label): \(count)")
        }
        return lines
    }

    private func report(
        _ tally: RewriteTally,
        barriers: [Int64: String],
        contourFiles: [URL],
        log: (String) -> Void
    ) {
        var kinds: [String: Int] = [:]
        for kind in barriers.values { kinds[kind, default: 0] += 1 }
        log(
            "annotated \(tally.barriers) barrier node(s): "
                + kinds.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }
                .joined(separator: ", ")
        )
        if tally.ferrataEnds > 0 { log("marked \(tally.ferrataEnds) via ferrata end(s)") }
        if tally.contourBlocks > 0 {
            log("folded \(contourFiles.count) contour file(s) in, \(tally.contourBlocks) block(s)")
        }
        if tally.droppedDescriptions > 0 {
            log("dropped \(tally.droppedDescriptions) description(s) that only repeated the name")
        }
        if tally.repeatedVenues > 0 {
            log("marked \(tally.repeatedVenues) area(s) that repeat an enclosing venue")
        }
        if tally.renamed > 0 {
            log("named \(tally.renamed) object(s) another way: the code page has no letters for their own name")
        }
    }
}
