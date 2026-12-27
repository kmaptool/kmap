import Foundation

/// What mkgmap's rules cannot do, done to each extract before the split: barriers sorted by the way
/// they stand on, road ends repaired, contours folded in.
struct AnnotateStep: BuildStep {
    /// A pass holds about this many times its extract's size.
    private static let memoryPerByte = 14.0
    private static let mostAtOnce = 3

    let context: BuildContext
    let contours: Task<[URL], Error>
    let terrain: Gate<[URL]>
    let scope: AnnotateScope

    init(context: BuildContext, contours: Task<[URL], Error>, terrain: Gate<[URL]>) {
        self.context = context
        self.contours = contours
        self.terrain = terrain
        scope = AnnotateScope(recipe: context.recipe)
    }

    func run(_ extracts: [URL], report: ProgressReport) async throws -> [String] {
        if extracts.count > 1 { log.step(scope.title + " — \(extracts.count) region(s) at once") }
        let sizes = extracts.map { FileTools.size(of: $0) }
        let progress = ParallelProgress(
            weights: sizes.map(Double.init),
            into: report
        )
        let outlines = scope.repairsRoads ? await context.outlines.all() : []
        // The smallest first: each region waits for the plans before, and has its lane meanwhile.
        let order = extracts.indices.sorted { (sizes[$0], $0) < (sizes[$1], $1) }
        let relay = RepairRelay(order: order)
        let regions = extracts.enumerated().map { index, extract in
            RegionAnnotation(
                context: context,
                scope: scope,
                extract: extract,
                index: index,
                alone: extracts.count == 1,
                contours: index == 0 ? contours : nil,
                terrain: terrain,
                outlines: outlines,
                relay: relay,
                progress: progress.piece(index)
            )
        }
        let lanes = lanes(holding: sizes.max() ?? 0)
        var scanned = try await inLanes(order.map { regions[$0] }, atOnce: lanes) { try await $0.scan() }
        // Each extract gets what was found in all.
        let repair = JointRepair(scanned.map { $0?.repair ?? RepairScanResult() }, changes: relay.all.changes)
        let barriers = JointBarriers(scanned.map { $0?.barriers ?? BarrierTags() })
        // The splitter takes an object from the first extract that has it.
        let venues = scanned.reduce(into: VenueKeepers()) { $0.join($1?.venues ?? VenueKeepers()) }
        for index in scanned.indices where scanned[index] != nil {
            scanned[index]?.repair = repair.share(of: index)
            scanned[index]?.barriers = barriers.share(of: index)
            scanned[index]?.venues = venues
        }
        return try await inLanes(regions, atOnce: lanes) { [scanned] region in
            defer { region.progress(1) }
            return try await region.write(scanned[region.index])
        }
        .flatMap { $0 }
    }

    /// - Parameter largest: the bytes of the largest extract.
    private func lanes(holding largest: Int64) -> Int {
        let lanes = Machine.lanes(Self.mostAtOnce, holdingEach: Double(largest) * Self.memoryPerByte / 1_073_741_824)
        if lanes < min(Self.mostAtOnce, recipe.regions.count) {
            log.append(
                "\(Machine.memoryGB) GB of memory — annotating"
                    + " \(lanes == 1 ? "one region" : "\(lanes) regions") at a time"
            )
        }
        return lanes
    }

    /// - Returns: what `work` made of each region, in their order.
    private func inLanes<Made: Sendable>(
        _ regions: [RegionAnnotation],
        atOnce lanes: Int,
        _ work: @escaping @Sendable (RegionAnnotation) async throws -> Made
    ) async throws -> [Made] {
        // Not returned through the group: see `ExtractLocator.newestAnswering`.
        let made = Locked([Made?](repeating: nil, count: regions.count))
        try await withThrowingTaskGroup(of: Void.self) { group in
            var next = 0
            var running = 0
            func launch() {
                let region = regions[next]
                // The stage reads as waiting only when every lane does.
                board.beginLane(.split)
                group.addTask {
                    let one = try await work(region)
                    made.withLock { $0[region.index] = one }
                }
                next += 1
                running += 1
            }
            while next < regions.count && running < lanes { launch() }
            // A region that throws ends the split and its lanes.
            defer { for _ in 0..<running { board.endLane(.split) } }
            while running > 0 {
                try await group.next()
                running -= 1
                // Before the lane ends, so the count never dips.
                if next < regions.count { launch() }
                board.endLane(.split)
            }
        }
        return made.withLock { $0 }.compactMap { $0 }
    }
}
