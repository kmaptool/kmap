import Foundation

/// 1 degree cell at a time, each into its own range of ids: the splitter takes ids ascending
/// across the input.
struct ContourTracing: BuildStep {
    let context: BuildContext
    let relief: Relief
    let progress: ElevationProgress

    func run(_ extracts: [URL]) async throws -> [URL] {
        let folder = workDirectory.appendingPathComponent("contours", isDirectory: true)
        FileTools.removeIfPresent(folder)
        Folders.ensure(folder)
        let cells = relief.ground.contourCells
        log.append("\(cells.count) cell(s) to contour at \(recipe.contourInterval) m")
        let (files, read) = try await trace(cells, of: extracts, into: folder)
        try Task.checkCancellation()
        guard read > 0 else { throw BuildError.noContours(recipe.coverage.display) }
        guard !files.isEmpty else {
            log.ok("no contours: the ground lies wholly between 2 levels")
            return []
        }
        log.ok("\(files.count) contour file(s), \(Fmt.bytes(files.reduce(Int64(0)) { $0 + FileTools.size(of: $1) }))")
        return files
    }

    /// - Returns: the files written, in the order of the cells, and the number of cells that read.
    ///   A file of an earlier build may not have been deleted.
    private func trace(_ cells: [BBox], of extracts: [URL], into folder: URL) async throws -> (files: [URL], read: Int)
    {
        let limits = ContourLimits(context: context), lanes = Workers.besideIO
        let outline = await limits.outline()
        let finding = board.report(.elevationBuild).part(.water, of: progress.course)
        let water = await timings.measure(.elevationBuild, "find the water") {
            await limits.water(of: extracts, report: finding)
        }
        let contours = CellContours(
            context: context,
            store: relief.store,
            mask: outline,
            water: water,
            folder: folder,
            memory: MemoryBudget(bytes: MachineMemory.bytesForStage)
        )
        let traced = Counter(), files = Locked<[Int: URL]>([:])
        let watch = watch(of: cells.count) { traced.value }
        defer { watch.cancel() }

        ContourTiming.begin()
        let started = Date()
        try await timings.measure(.elevationBuild, "trace the contours") {
            try await TaskLanes.run(cells.count, atOnce: lanes) { index in
                let file = try await contours.trace(cells[index], index: index)
                files.withLock { $0[index] = file }
                traced.increment()
            }
        }
        for line in ContourTiming.report(wall: Date().timeIntervalSince(started), lanes: lanes) {
            log.debug(line, stage: StageID.elevationBuild.rawValue)
        }
        return (files.withLock { $0.sorted { $0.key < $1.key }.map(\.value) }, contours.read.value)
    }

    private func watch(of total: Int, done: @escaping @Sendable () -> Int) -> Task<Void, Never> {
        let (board, course) = (board, progress.course)
        return Task {
            while !Task.isCancelled {
                let done = done()
                board.detail(
                    .elevationBuild,
                    t("cells traced: %d/%d", done, total),
                    fraction: course.position(.trace, at: Double(done) / Double(max(1, total)))
                )
                try? await Task.sleep(nanoseconds: StageBoard.watchTick)
            }
        }
    }
}
