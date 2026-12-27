import Foundation

/// Sources published as a GeoTIFF per degree (Copernicus, FABDEM), put on the arc-second grid.
struct TiledDEMFetch<Source: DEMTileSource>: BuildStep {
    let context: BuildContext
    let relief: Relief
    let progress: ElevationProgress
    let lists: DEMTileLists
    let source: Source

    func run(_ step: FetchStep) async throws -> [UnreachedCells] {
        let wanted = SourceCells(context: context, relief: relief).left(to: source)
        guard !wanted.isEmpty else { return [] }
        let share = await lists.share(source, of: wanted)
        var damaged = Set<DegreeCell>(), unreached: [UnreachedCells] = []
        if share.unconverted.isEmpty {
            log.debug("all \(wanted.count) \(source.label) tile(s) already converted")
        } else {
            (damaged, unreached) = try await fetch(share, of: wanted, step)
        }
        releaseDownloads(of: wanted, damaged: damaged)
        try await EdgeSettling(context: context, source: source).run(wanted)
        return unreached
    }

    /// - Returns: the cells whose downloads do not read, and those that did not come.
    private func fetch(
        _ share: DEMTileShare,
        of wanted: [DegreeCell],
        _ step: FetchStep
    ) async throws -> (damaged: Set<DegreeCell>, unreached: [UnreachedCells]) {
        announce(share)
        if !share.asked.isEmpty || !share.kept.isEmpty {
            try Paths.make(source.cacheDirectory)
            try Paths.make(source.tifCacheDirectory)
        }
        if !share.asked.isEmpty { progress.fetchStarted() }
        var arrivals = try await TifDownload(context: context, source: source, listed: share.listed)
            .run(share.asked, report: step.report)
        arrivals.absent += share.unpublished
        var unreached = arrivals.unreached(of: source.label)
        let absent = arrivals.absent.count
        let downloaded = share.unconverted.filter { FileTools.exists(source.downloadedTif($0)) }
        // Another kmap takes away a download once it is converted, and also one that does not read.
        let lost = Set(share.kept + arrivals.fetched).subtracting(downloaded).filter { !source.has($0) }
        if !lost.isEmpty {
            let cells = share.unconverted.filter(lost.contains)
            unreached.append(
                UnreachedCells(source: source.label, cells: cells, reason: .refused(DownloadTakenAway()))
            )
        }
        guard !downloaded.isEmpty else {
            if absent == wanted.count { log.ok("no \(source.label) tiles for this map") }
            return ([], unreached)
        }
        // Without them the build may fail, and at the download.
        if step.endsDownloads, unreached.allSatisfy({ $0.trouble == nil }) { progress.downloadsFinished() }
        progress.buildStarted(t("converting"))
        let (converted, damaged, empty) = try await convert(downloaded, step)
        if !empty.isEmpty {
            unreached.append(UnreachedCells(source: source.label, cells: empty, reason: .unpublished))
        }
        log.ok(
            "\(converted) \(source.label) tile(s) converted"
                + (absent > 0 ? ", \(absent) not published" : "")
        )
        return (damaged, unreached)
    }

    private func announce(_ share: DEMTileShare) {
        let kept = share.kept.count
        if kept > 0 { log.append("\(kept) \(source.label) tile(s) already downloaded — kept from an interrupted run") }
        let unpublished = share.unpublished.count
        if unpublished > 0 {
            log.append(
                "\(unpublished) cell(s) not published by \(source.label), sea or outside the coverage — not requested"
            )
        }
        if !share.asked.isEmpty { log.step("fetching \(share.asked.count) \(source.label) tile(s)") }
    }

    /// On every core, from 1 mosaic: a grid's rim lies half a cell past its tile.
    /// A failed one only warns.
    /// - Returns: how many were converted, the cells whose downloads do not read, and those with
    ///   no height in theirs.
    private func convert(
        _ cells: [DegreeCell],
        _ step: FetchStep
    ) async throws -> (converted: Int, damaged: Set<DegreeCell>, empty: [DegreeCell]) {
        let mosaic = ElevationMosaic(converting: cells) { cell in
            let file = source.downloadedTif(cell)
            return FileTools.exists(file) ? file : nil
        }
        let converted = Counter(), empty = Locked(Set<DegreeCell>())
        let landing = HGTLanding(log: log, seams: source.seams)
        progress.conversionStarted(step.index, cells: cells.count)
        try await TaskLanes.run(cells.count, atOnce: Machine.workers) { index in
            let cell = cells[index]
            do {
                try landing.land(cell, from: mosaic)
                converted.increment()
            } catch {
                try control.rethrowIfFinal(error)
                if error is HGTTrouble { empty.withLock { _ = $0.insert(cell) } }
                log.warn("\(cell.name): could not be converted — \(ErrorWords.of(error))")
            }
            progress.cellConverted()
        }
        // The format of a source is one that reads, so a file refused was damaged on the way.
        let damaged = cells.filter { mosaic.failure($0) is GeoTIFFTrouble }
        let none = empty.withLock { $0 }
        return (converted.value, Set(damaged), cells.filter { none.contains($0) && !source.has($0) })
    }

    /// Not before all are converted, as they are read across the joins, nor while the mosaic has
    /// them open: Windows does not delete a file that is mapped. A failed cell keeps its download
    /// unless it does not read: kept, it would fail every later build.
    private func releaseDownloads(of cells: [DegreeCell], damaged: Set<DegreeCell>) {
        for cell in cells {
            let tif = source.downloadedTif(cell)
            guard FileTools.exists(tif) else { continue }
            if source.has(cell) {
                FileTools.removeIfPresent(tif)
            } else if damaged.contains(cell) {
                log.warn("\(tif.lastPathComponent) would not read — it is fetched again on the next build")
                FileTools.removeIfPresent(tif)
            }
        }
    }
}
