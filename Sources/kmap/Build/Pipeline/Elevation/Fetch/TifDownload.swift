import Foundation

struct TifDownload<Source: DEMTileSource>: BuildStep {
    let context: BuildContext
    let source: Source
    /// From the source's own list, so a tile that is not there is not open sea.
    let listed: Bool

    /// A server that fails ends the download, with what came before it kept. Throws only for what
    /// ends the build.
    func run(_ cells: [DegreeCell], report: ProgressReport) async throws -> TileArrivals {
        guard !cells.isEmpty else { return TileArrivals() }
        let settled = Locked<[Int: TifOutcome]>([:]), refusal = Locked<Error?>(nil), flight = Flight()
        let watch = FetchWatch(board: board, source: source.family, total: cells.count, flight: flight, report: report)
        var arrivals = TileArrivals()
        do {
            try await watch.during({ settled.withLock { $0.count } }) {
                try await TaskLanes.run(cells.count, atOnce: ElevationFetch.lanes) { index in
                    let outcome = try await fetch(cells[index], flight) { error in
                        refusal.withLock { $0 = error }
                    }
                    settled.withLock { $0[index] = outcome }
                }
            }
        } catch {
            try control.rethrowIfFinal(error)
            arrivals.trouble = error
        }
        let outcomes = settled.withLock { $0 }
        arrivals.fetched = cells.indices.filter { outcomes[$0] == .fetched }.map { cells[$0] }
        arrivals.absent = cells.indices.filter { outcomes[$0] == .absent }.map { cells[$0] }
        arrivals.refused = cells.indices.filter { outcomes[$0] == .refused }.map { cells[$0] }
        arrivals.refusal = refusal.withLock { $0 }
        arrivals.unsettled = cells.indices.filter { outcomes[$0] == nil }.map { cells[$0] }
        return arrivals
    }

    private func fetch(
        _ cell: DegreeCell,
        _ flight: Flight,
        refused: (Error) -> Void
    ) async throws -> TifOutcome {
        guard let url = source.tileURL(cell) else { return .unaddressed }
        let tif = source.downloadedTif(cell)
        let downloader = Downloader(log: log, server: control.servers)
        flight.joined(downloader)
        defer { flight.left(downloader) }
        do {
            // Moved in whole: being in the cache is the mark.
            let assembling = tif.deletingPathExtension().appendingPathExtension(CacheNames.assembling)
            let lock = try await downloader.holdingDownload(of: assembling)
            defer { withExtendedLifetime(lock) {} }
            if FileTools.exists(tif) || source.has(cell) {
                return .fetched
            }
            // With several tiles in flight the link is busy.
            try await downloader.download(url: url, to: assembling, connections: 2, lockHeld: true)
            try FileReplacement.replace(tif, with: assembling)
            return .fetched
        } catch  where control.servers.isLost(only: url, by: error) {
            if !listed, source.isAbsent(error) { return .absent }
            // Left to the later sources, and requested again next time.
            log.warn(
                "\(cell.name): not received from the source (\(ErrorWords.of(error))) — not treated as open sea"
            )
            refused(error)
            return .refused
        }
    }
}
