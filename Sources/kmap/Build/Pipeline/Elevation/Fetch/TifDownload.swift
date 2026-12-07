import Foundation

struct TifDownload<Source: DEMTileSource>: BuildStep {
    let context: BuildContext
    let source: Source
    /// From the source's own list, so a refusal is not open sea.
    let listed: Bool

    func run(_ cells: [(lat: Int, lon: Int)], report: ProgressReport) async throws -> Int {
        guard !cells.isEmpty else { return 0 }
        let settled = Counter(), absent = Counter(), flight = Flight()
        let watch = FetchWatch(board: board, source: source.family, total: cells.count, flight: flight, report: report)
            .start { settled.value }
        defer { watch.cancel() }
        try await TaskLanes.run(cells.count, atOnce: ElevationFetch.lanes) { index in
            if try await fetch(cells[index], flight) == .absent { absent.increment() }
            settled.increment()
        }
        return absent.value
    }

    private func fetch(_ cell: (lat: Int, lon: Int), _ flight: Flight) async throws -> TifOutcome {
        guard let url = source.tileURL(lat: cell.lat, lon: cell.lon) else { return .unaddressed }
        let tif = source.downloadedTif(lat: cell.lat, lon: cell.lon)
        let downloader = Downloader(log: log)
        flight.joined(downloader)
        var arrived: Int64 = 0
        defer { flight.left(downloader, carrying: arrived) }
        do {
            // Moved in whole: being in the cache is the mark.
            let assembling = tif.deletingPathExtension().appendingPathExtension("assembling")
            let lock = try await downloader.holdingDownload(of: assembling)
            defer { withExtendedLifetime(lock) {} }
            if FileTools.exists(tif) || FileTools.exists(source.cachedTile(lat: cell.lat, lon: cell.lon)) {
                return .fetched
            }
            // With several tiles in flight the link is busy.
            try await downloader.download(url: url, to: assembling, connections: 2, lockHeld: true)
            try FileTools.move(assembling, to: tif)
            arrived = FileTools.size(of: tif)
            return .fetched
        } catch let error where source.isAbsent(error) {
            guard listed else { return .absent }
            // Left to the later sources, and asked for again next time.
            let name = HGTName.of(lat: cell.lat, lon: cell.lon)
            log.warn("\(name): the source lists it but refused it (\(ErrorWords.of(error))) — not open sea")
            return .refused
        }
    }
}
