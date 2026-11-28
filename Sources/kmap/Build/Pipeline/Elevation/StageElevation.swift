import Foundation

/// Stage 3: the elevation data every contour and the DEM layer are made from.
///
/// Copernicus and FABDEM GeoTIFF, GEDTM30 by range, Viewfinder zip archives, SRTM and ALOS
/// through pyhgtmap: all converted to a `.hgt` grid of 3601x3601 nodes per degree.
extension BuildPipeline {
    // MARK: 3 — elevation

    /// Populates the .hgt cache (used by the DEM layer) and, when asked, generates contour
    /// line files. Both come from the same downloaded elevation tiles.
    /// `terrain` opens with the directories the DEM layer reads, once their tiles are on
    /// disk: before the contours are traced and the summits raised.
    func buildElevation(extracts: [URL], terrain: Gate<[URL]>? = nil) async throws -> [URL] {
        guard recipe.needsElevationData else {
            // Nothing fetched: the repair takes what the cache holds of the chosen sources.
            terrain?.open(demSearchPaths())
            set(.elevation, .skipped, t("not requested"))
            set(.elevationBuild, .skipped, t("not requested"))
            return []
        }
        set(.elevation, .running, t("preparing"))
        Paths.ensure(Paths.hgtCache)
        let bytes = extracts.reduce(Int64(0)) { $0 + FileTools.size(of: $1) }
        // A damaged extract runs this again.
        state.withLock {
            $0.elevationExtractBytes = bytes
            $0.elevationFetched = false
            $0.conversion = (0, 0)
        }

        let bbox = recipe.coverage
        guard bbox.isValid else {
            throw BuildError.noBoundingBox(recipe.mapName)
        }
        await trimElevationCells()
        let expectedTiles = max(1, elevationCells().count)
        log.step("elevation data for \(expectedTiles) × 1° tile(s) from \(recipe.demSources)")
        warnIfCredentialsMissing()

        try await measure(.elevation, "fetch the tiles") {
            try await fetchElevationTiles(covering: bbox)
        }
        // Each source closes the download half as it finishes its own fetching, so this
        // is only the backstop for a source that returned without reaching that point.
        elevationDownloadsFinished()
        elevationBuildStarted("preparing")
        forgetDEMSearchPaths()
        terrain?.open(demSearchPaths())

        let contourDir = workDirectory.appendingPathComponent("contours", isDirectory: true)
        FileTools.removeIfPresent(contourDir)
        Paths.ensure(contourDir)

        guard recipe.contours else {
            // DEM only: the tiles fetched above are all it needs.
            let count = mapHGTCount()
            guard count > 0 else { throw BuildError.noElevationTiles }
            log.ok("\(count) elevation tile(s) cached for the DEM layer")
            advance(.elevationBuild, fraction: elevationBuildCourse().position(.summits))
            await measure(.elevationBuild, "burn the summits in") {
                await burnPeakElevations(extracts: extracts)
            }
            // Nothing converted and no summits: skipped.
            let worked = state.withLock { $0.conversion.cells > 0 } || (recipe.demLayer && recipe.fixSummits)
            set(.elevationBuild, worked ? .done : .skipped, tn("%d elevation tile(s)", count))
            return []
        }

        // One 1° cell at a time, each into its own reserved id range: splitter requires
        // node ids to ascend across the whole input sequence.

        let cells = contourCells()
        log.append("\(cells.count) cell(s) to contour at \(recipe.contourInterval) m")

        let major = recipe.contourInterval * 10
        let medium = recipe.contourInterval * 5
        // One lane per worker. The tracer is single-threaded, and a lane holds a 26 MB
        // grid plus its working set, so a machine short of memory runs fewer lanes.
        let concurrency = Machine.lanes(max(1, Machine.workers), holdingEach: 0.7)
        if concurrency < max(1, Machine.workers) {
            log.append(
                "\(Machine.memoryGB) GB of memory — tracing \(concurrency) cell(s)"
                    + " at a time rather than \(Machine.workers)"
            )
        }

        try await traceContourCells(
            cells,
            extracts: extracts,
            into: contourDir,
            major: major,
            medium: medium,
            concurrency: concurrency
        )
        try Task.checkCancellation()

        let produced = Self.byCell(
            FileTools.contents(of: contourDir).filter {
                let name = $0.lastPathComponent
                return name.hasPrefix("contour") && (name.hasSuffix(".pbf") || name.hasSuffix(".osm"))
            }
        )

        if recipe.contours {
            guard !produced.isEmpty else {
                throw BuildError.noContours(bbox.display)
            }
            let bytes = produced.reduce(Int64(0)) { $0 + FileTools.size(of: $1) }
            log.ok("\(produced.count) contour file(s), \(Fmt.bytes(bytes))")
        }

        if recipe.demLayer {
            let count = mapHGTCount()
            guard count > 0 else {
                throw BuildError.noElevationTiles
            }
            log.ok("\(count) elevation tile(s) cached for the DEM layer")
        }

        // Summits go in after tracing: raising a cell would change the contours there,
        // while the DEM layer reads the tiles as they end up.
        advance(.elevationBuild, fraction: elevationBuildCourse().position(.summits))
        await measure(.elevationBuild, "burn the summits in") {
            await burnPeakElevations(extracts: extracts)
        }
        set(
            .elevationBuild,
            .done,
            recipe.contours ? tn("%d contour file(s)", produced.count) : tn("%d elevation tile(s)", mapHGTCount())
        )
        return produced
    }

    /// Contour files by cell number, the order their id ranges were handed out in. From
    /// 10000 cells on the names no longer sort so.
    static func byCell(_ files: [URL]) -> [URL] {
        func cell(_ file: URL) -> Int {
            Int(file.lastPathComponent.dropFirst("contour".count).prefix { $0.isASCII && $0.isNumber }) ?? .max
        }
        return files.map { (cell: cell($0), file: $0) }
            .sorted { ($0.cell, $0.file.lastPathComponent) < ($1.cell, $1.file.lastPathComponent) }
            .map(\.file)
    }

    /// Traces every cell's contours, `concurrency` at a time, with a live progress
    /// line. Each cell writes into its own reserved id range, so order changes nothing.
    private func traceContourCells(
        _ cells: [BBox],
        extracts: [URL],
        into contourDir: URL,
        major: Int,
        medium: Int,
        concurrency: Int
    ) async throws {
        // The outline every cell's contours are cut to, fetched once for the build.
        let mask = await regionMask()
        let (course, board) = (elevationBuildCourse(), board)
        let finding = report(.elevationBuild).part(.water, of: course)
        // And the water they stop at: a contour is not drawn across a lake.
        // Read on a plain queue thread: the passes block on every core, and blocking the
        // cooperative pool would starve whatever else is awaiting.
        let water = await measure(.elevationBuild, "find the water") {
            await withCheckedContinuation { done in
                DispatchQueue.global(qos: .userInitiated).async {
                    done.resume(
                        returning: self.standingWater(in: extracts, progress: finding)
                    )
                }
            }
        }
        let completed = Counter()
        let total = cells.count
        let monitor = Task {
            while !Task.isCancelled {
                let done = completed.value
                board.detail(
                    .elevationBuild,
                    t("cells traced: %d/%d", done, total),
                    fraction: course.position(.trace, at: Double(done) / Double(max(1, total)))
                )
                try? await Task.sleep(nanoseconds: Self.watchTick)
            }
        }
        defer { monitor.cancel() }

        ContourTiming.begin()
        let tracingStarted = Date()
        try await measure(.elevationBuild, "trace the contours") {
            try await withThrowingTaskGroup(of: Void.self) { group in
                var next = 0
                var running = 0

                func launch(_ index: Int) {
                    let cell = cells[index]
                    group.addTask { [weak self] in
                        guard let self else { return }
                        try await self.contourCell(
                            cell,
                            index: index,
                            mask: mask,
                            water: water,
                            directory: contourDir,
                            major: major,
                            medium: medium
                        )
                        completed.increment()
                    }
                }

                while next < cells.count && running < concurrency {
                    launch(next); next += 1; running += 1
                }
                while running > 0 {
                    try await group.next()
                    running -= 1
                    // Cancellation is cooperative and the tracer is pure CPU: this is the
                    // one point, between cells, where it can take effect.
                    try Task.checkCancellation()
                    if next < cells.count { launch(next); next += 1; running += 1 }
                }
            }
        }
        for line in ContourTiming.report(
            wall: Date().timeIntervalSince(tracingStarted),
            lanes: concurrency
        ) {
            log.debug(line, stage: StageID.elevationBuild.rawValue)
        }
    }

    /// Called by a source as it goes to the network.
    func elevationFetchBegins() {
        state.withLock { $0.elevationFetched = true }
    }

    /// Closes the download half. Guarded, because several sources reach it and only the
    /// first arrival should stop that stage's clock.
    func elevationDownloadsFinished() {
        guard status(of: .elevation) == .running else { return }
        let tiles = tn("%d elevation tile(s)", mapHGTCount())
        if state.withLock({ $0.elevationFetched }) {
            set(.elevation, .done, tiles)
        } else {
            set(.elevation, .skipped, tiles + " · " + t("cached"))
        }
    }

    /// Opens the processing half, whether or not anything is still downloading.
    func elevationBuildStarted(_ detail: String) {
        guard status(of: .elevationBuild) != .running else { return }
        set(.elevationBuild, .running, detail)
    }
}
