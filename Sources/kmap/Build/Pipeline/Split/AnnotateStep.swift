import Foundation

/// What mkgmap's rules cannot do, done to each extract before the split: barriers told by the way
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
        if extracts.count > 1, let title = scope.title(foldsContours: recipe.contours) {
            log.step(title + " — \(extracts.count) region(s) at once")
        }
        let progress = ParallelProgress(
            weights: extracts.indices.map { scope.covers(region: $0) ? Double(FileTools.size(of: extracts[$0])) : 0 },
            into: report
        )
        return try await annotate(
            extracts.enumerated().map { index, extract in
                RegionAnnotation(
                    context: context,
                    scope: scope,
                    extract: extract,
                    index: index,
                    alone: extracts.count == 1,
                    contours: index == 0 ? contours : nil,
                    terrain: terrain,
                    progress: progress.piece(index)
                )
            },
            atOnce: lanes(for: extracts)
        )
    }

    private func lanes(for extracts: [URL]) -> Int {
        let largest = extracts.map { FileTools.size(of: $0) }.max() ?? 0
        let lanes = Machine.lanes(Self.mostAtOnce, holdingEach: Double(largest) * Self.memoryPerByte / 1_073_741_824)
        if lanes < min(Self.mostAtOnce, extracts.count) {
            log.append(
                "\(Machine.memoryGB) GB of memory — annotating"
                    + " \(lanes == 1 ? "one region" : "\(lanes) regions") at a time"
            )
        }
        return lanes
    }

    private func annotate(_ regions: [RegionAnnotation], atOnce lanes: Int) async throws -> [String] {
        // Not returned through the group: see `ExtractLocator.newestAnswering`.
        let files = Locked([[String]](repeating: [], count: regions.count))
        try await withThrowingTaskGroup(of: Void.self) { group in
            var next = 0
            var running = 0
            func launch() {
                let region = regions[next]
                // The stage reads as waiting only when every lane does.
                board.beginLane(.split)
                group.addTask {
                    let made = try await region.run()
                    region.progress(1)
                    files.withLock { $0[region.index] = made }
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
        return files.withLock { $0 }.flatMap { $0 }
    }
}
