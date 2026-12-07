import Foundation

/// Sources published as a GeoTIFF per degree (Copernicus, FABDEM), put on the arc-second grid.
struct TiledDEMFetch<Source: DEMTileSource>: BuildStep {
    let context: BuildContext
    let relief: Relief
    let progress: ElevationProgress
    let lists: DEMTileLists
    let source: Source

    func run(last: Bool, report: ProgressReport) async throws {
        Paths.ensure(source.cacheDirectory)
        let wanted = SourceCells(context: context, relief: relief).left(to: source.sourceID)
        guard !wanted.isEmpty else { return }
        let share = await lists.share(source, of: wanted)
        guard !share.unconverted.isEmpty else {
            log.debug("all \(wanted.count) \(source.label) tile(s) already converted")
            return
        }
        Paths.ensure(source.tifCacheDirectory)
        announce(share)
        if !share.asked.isEmpty { progress.fetchStarted() }
        let absent =
            try await TifDownload(context: context, source: source, listed: share.listed).run(
                share.asked,
                report: report
            )
            + share.unpublished
        let downloaded = share.unconverted.filter {
            FileTools.exists(source.downloadedTif(lat: $0.lat, lon: $0.lon))
        }
        guard !downloaded.isEmpty else {
            log.ok("no \(source.label) tiles here — \(absent) cell(s) are open sea")
            if last, relief.store.count() == 0 { throw BuildError.noElevationTiles }
            return
        }
        if last { progress.downloadsFinished() }
        progress.buildStarted(t("converting"))
        let converted = try await convert(downloaded)
        log.ok(
            "\(converted) \(source.label) tile(s) converted"
                + (absent > 0 ? ", \(absent) not in the bucket (open sea)" : "")
        )
        if converted == 0, last, relief.store.count() == 0 { throw BuildError.noElevationTiles }
    }

    private func announce(_ share: DEMTileShare) {
        let kept = share.unconverted.count - share.missing.count
        if kept > 0 { log.append("\(kept) \(source.label) tile(s) already downloaded — kept from an interrupted run") }
        if share.unpublished > 0 {
            log.append(
                "\(share.unpublished) cell(s) \(source.label) does not publish, sea or beyond it — not asked for"
            )
        }
        if !share.asked.isEmpty { log.step("fetching \(share.asked.count) \(source.label) tile(s)") }
    }

    /// On every core, from 1 mosaic: a grid's rim lies half a cell past its tile.
    /// - Returns: how many were converted. A failure only warns.
    private func convert(_ cells: [(lat: Int, lon: Int)]) async throws -> Int {
        let mosaic = HGTConversion.Mosaic(converting: cells) { lat, lon in
            let file = source.downloadedTif(lat: lat, lon: lon)
            return FileTools.exists(file) ? file : nil
        }
        let converted = Counter(), landing = HGTLanding(log: log)
        progress.conversionStarted(cells.count)
        try await TaskLanes.run(cells.count, atOnce: Machine.workers) { index in
            let cell = cells[index]
            do {
                try landing.land(
                    cell,
                    from: mosaic,
                    to: source.cachedTile(lat: cell.lat, lon: cell.lon),
                    nodes: source.nodes
                )
                converted.increment()
            } catch {
                log.warn(
                    "\(HGTName.of(lat: cell.lat, lon: cell.lon)): could not be converted — \(ErrorWords.of(error))"
                )
            }
            progress.cellConverted()
        }
        releaseDownloads(of: cells, mosaic)
        return converted.value
    }

    /// Not before all are converted, as they are read across the joins. A failed cell keeps its
    /// download unless it does not read: kept, it would fail every later build.
    private func releaseDownloads(of cells: [(lat: Int, lon: Int)], _ mosaic: HGTConversion.Mosaic) {
        for cell in cells {
            let tif = source.downloadedTif(lat: cell.lat, lon: cell.lon)
            if FileTools.exists(source.cachedTile(lat: cell.lat, lon: cell.lon)) {
                FileTools.removeIfPresent(tif)
            } else if let failure = mosaic.failure(lat: cell.lat, lon: cell.lon), GeoTIFF.Trouble.isDamage(failure) {
                log.warn("\(tif.lastPathComponent) would not read — it is fetched again on the next build")
                FileTools.removeIfPresent(tif)
            }
        }
    }
}
