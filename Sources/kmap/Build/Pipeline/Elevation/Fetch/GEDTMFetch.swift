import Foundation

/// 1 huge file: the tiles under the cells are fetched by range in lanes.
struct GEDTMFetch: BuildStep {
    let context: BuildContext
    let relief: Relief
    let progress: ElevationProgress
    let source: GEDTM30

    func run(last: Bool, report: ProgressReport) async throws {
        Paths.ensure(source.cacheDirectory)
        let wanted = SourceCells(context: context, relief: relief).left(to: source.sourceID)
        guard !wanted.isEmpty else { return }
        // To the end: another kmap would clear chunks this one still converts from.
        Paths.ensure(source.chunkDirectory)
        let lock = try await Downloader(log: log).holdingDownload(of: source.chunkDirectory)
        defer { withExtendedLifetime(lock) {} }
        let unconverted = wanted.filter { !source.isDone(lat: $0.lat, lon: $0.lon) }
        guard !unconverted.isEmpty else {
            log.debug("all \(wanted.count) \(source.label) cell(s) already done")
            return
        }

        source.dropStaleChunks()
        log.step("reading the \(source.label) tile index")
        let read = source.remote()
        let layout = try await GEDTM30.parsing { try await GEDTM30.layout(read: read) }
        let needs = try needs(of: unconverted, layout)
        let under = Set(needs.flatMap(\.tiles))
        let spans = try await GEDTM30.parsing { try await GEDTM30.spans(of: under, in: layout, read: read) }
        try await download(Array(spans.sorted { $0.key < $1.key }.map(\.value)), report: report)

        if last { progress.downloadsFinished() }
        progress.buildStarted(t("converting"))
        let outcome = try await convert(needs, layout: layout, spans: spans)
        // A chunk goes once no cell needing it is left.
        let kept = Set(outcome.failed.flatMap(\.tiles))
        for (tile, span) in spans where !kept.contains(tile) { FileTools.removeIfPresent(source.chunk(span)) }
        log.ok(
            "\(outcome.converted) \(source.label) tile(s) converted"
                + (outcome.sea > 0 ? ", \(outcome.sea) open sea" : "")
        )
        if outcome.converted == 0, last, relief.store.count() == 0 { throw BuildError.noElevationTiles }
    }

    /// One outside the source is remembered, so a rebuild skips the index.
    private func needs(
        of cells: [(lat: Int, lon: Int)],
        _ layout: GEDTM30.Layout
    ) throws -> [GEDTMCellNeed] {
        var needs: [GEDTMCellNeed] = []
        for cell in cells {
            let tiles = try layout.tiles(lat: cell.lat, lon: cell.lon, nodes: source.nodes)
            if tiles.isEmpty {
                try? source.leave(source.outsideMark(lat: cell.lat, lon: cell.lon))
            } else {
                needs.append(GEDTMCellNeed(cell: cell, tiles: tiles))
            }
        }
        if needs.count < cells.count {
            log.append("\(cells.count - needs.count) cell(s) lie outside \(source.label), 65S to 85N")
        }
        return needs
    }

    /// Only what is missing: a chunk on disk is whole.
    private func download(_ spans: [GEDTM30.Span], report: ProgressReport) async throws {
        let chunks = spans.filter { $0.count > 0 && !FileTools.exists(source.chunk($0)) }
        let weight = chunks.reduce(0) { $0 + $1.count }
        log.step("fetching \(chunks.count) \(source.label) tile(s), \(Fmt.bytes(Int64(weight)))")
        guard !chunks.isEmpty else { return }
        progress.fetchStarted()
        let fetched = Counter(), flight = Flight()
        let watch = FetchWatch(board: board, source: source.label, total: chunks.count, flight: flight, report: report)
            .start { fetched.value }
        defer { watch.cancel() }
        try await TaskLanes.run(chunks.count, atOnce: ElevationFetch.lanes) { index in
            let span = chunks[index], downloader = Downloader(log: log)
            flight.joined(downloader)
            var arrived: Int64 = 0
            defer { flight.left(downloader, carrying: arrived) }
            try await downloader.download(
                url: source.url,
                from: span.offset,
                count: Int64(span.count),
                to: source.chunk(span),
                locking: false
            )
            arrived = Int64(span.count)
            fetched.increment()
        }
    }

    /// Each decodes its own tiles: a shared cache over a wide region would hold gigabytes.
    private func convert(
        _ needs: [GEDTMCellNeed],
        layout: GEDTM30.Layout,
        spans: [Int: GEDTM30.Span]
    ) async throws -> (converted: Int, sea: Int, failed: [GEDTMCellNeed]) {
        let converted = Counter()
        let sea = Counter()
        let failed = Locked<[Int]>([])
        progress.conversionStarted(needs.count)
        try await TaskLanes.run(needs.count, atOnce: Machine.workers) { index in
            let cell = needs[index].cell
            let name = HGTName.of(lat: cell.lat, lon: cell.lon)
            let destination = source.cachedTile(lat: cell.lat, lon: cell.lon)
            do {
                let ground = try source.write(lat: cell.lat, lon: cell.lon, layout: layout, to: destination) {
                    tile in
                    guard let span = spans[tile], span.count > 0 else { return nil }
                    // A chunk that does not decode is fetched again next time.
                    do {
                        let data = try Data(contentsOf: source.chunk(span))
                        guard data.count == span.count else { throw GEDTM30.Trouble.truncated }
                        return try GEDTM30.decode(data, layout: layout)
                    } catch {
                        FileTools.removeIfPresent(source.chunk(span))
                        throw error
                    }
                }
                if ground > 0 {
                    converted.increment()
                } else {
                    try source.leave(source.seaMark(lat: cell.lat, lon: cell.lon))
                    sea.increment()
                }
            } catch {
                FileTools.removeIfPresent(destination)
                failed.withLock { $0.append(index) }
                log.warn("\(name): could not be converted — \(ErrorWords.of(error))")
            }
            progress.cellConverted()
        }
        let lost = failed.withLock { $0 }.map { needs[$0] }
        return (converted.value, sea.value, lost)
    }
}
