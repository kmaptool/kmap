import Foundation

/// 1 degree cell at a time, each into its own range of ids: the splitter takes ids ascending
/// across the input.
struct ContourTracing: BuildStep {
    let context: BuildContext
    let relief: Relief
    let progress: ElevationProgress

    /// By number: from 10000 cells the names no longer sort so.
    static func byCell(_ files: [URL]) -> [URL] {
        func cell(_ file: URL) -> Int {
            Int(file.lastPathComponent.dropFirst("contour".count).prefix { $0.isASCII && $0.isNumber }) ?? .max
        }
        return files.map { (cell: cell($0), file: $0) }
            .sorted { ($0.cell, $0.file.lastPathComponent) < ($1.cell, $1.file.lastPathComponent) }
            .map(\.file)
    }

    func run(_ extracts: [URL]) async throws -> [URL] {
        let folder = workDirectory.appendingPathComponent("contours", isDirectory: true)
        FileTools.removeIfPresent(folder)
        Paths.ensure(folder)
        let cells = relief.ground.contourCells
        log.append("\(cells.count) cell(s) to contour at \(recipe.contourInterval) m")
        try await trace(cells, of: extracts, into: folder)
        try Task.checkCancellation()
        let files = Self.byCell(
            FileTools.contents(of: folder).filter {
                $0.lastPathComponent.hasPrefix("contour") && $0.lastPathComponent.hasSuffix(".pbf")
            }
        )
        guard !files.isEmpty else { throw BuildError.noContours(recipe.coverage.display) }
        log.ok("\(files.count) contour file(s), \(Fmt.bytes(files.reduce(Int64(0)) { $0 + FileTools.size(of: $1) }))")
        return files
    }

    private func trace(_ cells: [BBox], of extracts: [URL], into folder: URL) async throws {
        let limits = ContourLimits(context: context), lanes = lanes()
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
            folder: folder
        )
        let traced = Counter()
        let watch = watch(of: cells.count) { traced.value }
        defer { watch.cancel() }

        ContourTiming.begin()
        let started = Date()
        try await timings.measure(.elevationBuild, "trace the contours") {
            try await TaskLanes.run(cells.count, atOnce: lanes) { index in
                try contours.trace(cells[index], index: index)
                traced.increment()
            }
        }
        for line in ContourTiming.report(wall: Date().timeIntervalSince(started), lanes: lanes) {
            log.debug(line, stage: StageID.elevationBuild.rawValue)
        }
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

    /// A lane holds a grid of 26 MB and its working set.
    private func lanes() -> Int {
        let lanes = Machine.lanes(max(1, Machine.workers), holdingEach: 0.7)
        if lanes < max(1, Machine.workers) {
            log.append(
                "\(Machine.memoryGB) GB of memory — tracing \(lanes) cell(s)"
                    + " at a time rather than \(Machine.workers)"
            )
        }
        return lanes
    }
}
