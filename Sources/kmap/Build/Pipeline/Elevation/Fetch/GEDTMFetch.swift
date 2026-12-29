import Foundation

/// 1 huge file: the tiles under the cells are fetched by range in lanes.
struct GEDTMFetch: BuildStep {
    let context: BuildContext
    let relief: Relief
    let progress: ElevationProgress
    let source: GEDTM30

    func run(_ step: FetchStep) async throws -> [UnreachedCells] {
        let wanted = SourceCells(context: context, relief: relief).left(to: source)
        guard wanted.contains(where: { !source.isDone($0) }) else { return outside(wanted) }
        // To the end: another kmap would clear chunks this one still converts from.
        try Folders.make(source.chunks.directory)
        let lock = try await Downloader(log: log).holdingDownload(of: source.chunks.directory)
        defer { withExtendedLifetime(lock) {} }
        let unconverted = wanted.filter { !source.isDone($0) }
        guard !unconverted.isEmpty else {
            log.debug("all \(wanted.count) \(source.label) cell(s) already done")
            return outside(wanted)
        }
        try Folders.make(source.cacheDirectory)
        do {
            return try await fetch(unconverted, step) + outside(wanted)
        } catch {
            try control.rethrowIfFinal(error)
            let left = unconverted.filter { !source.isDone($0) }
            return [UnreachedCells(source: source.label, cells: left, reason: .cutShort(error))] + outside(wanted)
        }
    }

    private func outside(_ cells: [DegreeCell]) -> [UnreachedCells] {
        let cells = cells.filter(source.marks.isOutside)
        return cells.isEmpty ? [] : [UnreachedCells(source: source.label, cells: cells, reason: .unpublished)]
    }

    /// - Returns: the cells with a chunk that did not come. The others are converted.
    private func fetch(_ unconverted: [DegreeCell], _ step: FetchStep) async throws -> [UnreachedCells] {
        log.step("reading the \(source.label) tile index")
        let reader = RemoteFileReader(file: source.file, server: control.servers, log: log)
        let index = try await GEDTM30Index(reader)
        let needs = try needs(of: unconverted, index.layout)
        let spans = try await index.spans(of: Set(needs.flatMap(\.tiles)))
        let trouble = try await GEDTMDownload(
            context: context,
            source: source,
            copy: reader.copy,
            begins: { progress.fetchStarted() }
        )
        .run(spans.sorted { $0.key < $1.key }.map(\.value), report: step.report)
        guard let trouble else {
            if step.endsDownloads { progress.downloadsFinished() }
            try await convert(needs, of: needs, step, layout: index.layout, spans: spans)
            return []
        }
        // The file may be another one by now.
        if DownloadError.isOfTheFile(trouble) { source.file.forget() }
        let whole = needs.filter { $0.tiles.allSatisfy { spans[$0].map(source.chunks.has) ?? true } }
        if !whole.isEmpty { try await convert(whole, of: needs, step, layout: index.layout, spans: spans) }
        let left = Set(needs.map(\.cell)).subtracting(whole.map(\.cell))
        let cells = unconverted.filter(left.contains)
        return [UnreachedCells(source: source.label, cells: cells, reason: .cutShort(trouble))]
    }

    /// - Parameter all: the cells that need the chunks. One shared with a cell not converted now
    ///   stays.
    private func convert(
        _ needs: [GEDTMCellNeed],
        of all: [GEDTMCellNeed],
        _ step: FetchStep,
        layout: GEDTM30Layout,
        spans: [Int: GEDTM30Span]
    ) async throws {
        progress.buildStarted(t("converting"))
        progress.conversionStarted(step.index, cells: needs.count)
        let use = GEDTMChunkUse(all, files: spans.mapValues(source.chunks.file))
        let outcome = try await convert(needs, use, GEDTM30Conversion(layout: layout), spans: spans)
        log.ok(
            "\(outcome.converted) \(source.label) tile(s) converted"
                + (outcome.sea > 0 ? ", \(outcome.sea) open sea" : "")
        )
    }

    /// One outside the source is remembered, so a rebuild skips the index.
    private func needs(
        of cells: [DegreeCell],
        _ layout: GEDTM30Layout
    ) throws -> [GEDTMCellNeed] {
        var needs: [GEDTMCellNeed] = []
        for cell in cells {
            let tiles = try layout.tiles(under: cell)
            if tiles.isEmpty {
                try source.marks.leaveOutside(cell)
            } else {
                needs.append(GEDTMCellNeed(cell: cell, tiles: tiles))
            }
        }
        if needs.count < cells.count {
            log.append("\(cells.count - needs.count) cell(s) lie outside \(source.label), 65S to 85N")
        }
        return needs
    }

    /// Each decodes its own tiles: a shared cache over a wide region would hold gigabytes.
    private func convert(
        _ needs: [GEDTMCellNeed],
        _ use: GEDTMChunkUse,
        _ conversion: GEDTM30Conversion,
        spans: [Int: GEDTM30Span]
    ) async throws -> (converted: Int, sea: Int) {
        let converted = Counter()
        let sea = Counter()
        try await TaskLanes.run(needs.count, atOnce: Workers.besideIO) { index in
            let cell = needs[index].cell
            let destination = source.cachedTile(cell)
            do {
                let ground = try conversion.write(cell, to: destination) { tile in
                    guard let span = spans[tile], span.count > 0 else { return nil }
                    // A chunk that does not decode is fetched again next time.
                    let chunk = source.chunks.file(span)
                    do {
                        let data = try Data(contentsOf: chunk)
                        guard data.count == span.count else { throw GEDTM30Trouble.truncated }
                        return try conversion.samples(data)
                    } catch {
                        // Another cell on the same tile may have removed it.
                        guard FileTools.exists(chunk) else { throw GEDTM30Trouble.truncated }
                        // Its place may be of an earlier edition of the file.
                        source.file.forget()
                        FileTools.removeIfPresent(chunk)
                        throw error
                    }
                }
                if ground > 0 {
                    converted.increment()
                } else {
                    try source.marks.leaveSea(cell)
                    sea.increment()
                }
                use.converted(needs[index])
            } catch {
                try control.rethrowIfFinal(error)
                log.warn("\(cell.name): could not be converted — \(ErrorWords.of(error))")
            }
            progress.cellConverted()
        }
        return (converted.value, sea.value)
    }
}
