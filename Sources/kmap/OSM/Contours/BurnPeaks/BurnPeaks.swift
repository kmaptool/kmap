import Foundation

/// Writes the heights of OSM summits into the .hgt tiles. The cell of a summit is lower than the
/// summit, and the receiver interpolates around it, so the cell and the ring around it are raised
/// to `ele`: only up, and only where `ele` agrees with the highest ground nearby.
struct BurnPeaks {
    /// Cells each side of the summit, the reach of an interpolation at the node.
    private static let ring = 1

    /// 1 per region of the build.
    var extracts: [URL]
    /// The tiles, and where a raised one is written.
    var tiles: [DegreeCell: (source: URL, copy: URL)]
    /// The difference between `ele` and the highest ground within `radius` metres, in metres. Nil
    /// for 60, and more for a sharp summit.
    var threshold: Double?
    var radius = 100.0
    /// Checked between the tiles.
    var shouldStop: () -> Bool = { false }

    /// The tiles of a folder that are named after a cell.
    static func tiles(in folder: URL, to out: URL) -> [DegreeCell: (source: URL, copy: URL)] {
        var tiles: [DegreeCell: (source: URL, copy: URL)] = [:]
        for file in FolderListing.contents(of: FileTools.resolvingLinks(folder), extension: "hgt") {
            guard let cell = DegreeCell(name: file.deletingPathExtension().lastPathComponent) else { continue }
            tiles[cell] = (file, out.appendingPathComponent(file.lastPathComponent))
        }
        return tiles
    }

    func run() throws -> BurnPeaksReport {
        try run(summits: SummitScan.summits(in: extracts, shouldStop: shouldStop))
    }

    func run(summits: [Summit]) throws -> BurnPeaksReport {
        var report = BurnPeaksReport()
        report.peaks = summits.count
        // By tile, the squares that summits of the neighbours raise on it.
        var spill: [DegreeCell: [(square: SummitSquare, height: Int)]] = [:]
        let byTile = Dictionary(grouping: summits) { DegreeCell(holding: $0.lat, $0.lon) }
        for (degree, summits) in byTile.sorted(by: { $0.key.name < $1.key.name }) {
            if shouldStop() { throw CancellationError() }
            guard let files = tiles[degree] else {
                report.outside += summits.count
                continue
            }
            guard var tile = read(files.source, of: degree, report: &report) else { continue }
            // All by the ground as measured, before any is raised.
            var beside: [DegreeCell: SummitTile] = [:]
            let heights = summits.map { height(of: $0, on: tile, beside: &beside, report: &report) }
            for case (let summit, let height?) in zip(summits, heights) {
                let square = square(around: summit, on: tile, beside: &beside, report: &report)
                raise(summit, to: height, in: square, on: &tile, report: &report)
                for neighbour in tile.neighbours(of: tile.window(of: square)) {
                    spill[neighbour, default: []].append((square, height))
                }
            }
            try keep(tile, as: files.copy, in: &report)
        }
        for (degree, raised) in spill.sorted(by: { $0.key.name < $1.key.name }) {
            if shouldStop() { throw CancellationError() }
            guard let files = tiles[degree] else { continue }
            // The copy of this run already has its own summits raised.
            let copy = report.written.contains(files.copy.lastPathComponent) ? files.copy : nil
            guard var tile = read(files.source, of: degree, raisedIn: copy, report: &report) else { continue }
            for (square, height) in raised { tile.raise(tile.window(of: square), to: height) }
            try keep(tile, as: files.copy, in: &report)
        }
        return report
    }

    /// Nil for a tile that does not read. It is tried once.
    private func read(
        _ file: URL,
        of degree: DegreeCell,
        raisedIn copy: URL? = nil,
        report: inout BurnPeaksReport
    ) -> SummitTile? {
        guard report.unread[degree] == nil else { return nil }
        do {
            return try SummitTile(file, of: degree, raisedIn: copy)
        } catch {
            report.unread[degree] = error
            return nil
        }
    }

    private func neighbour(
        _ degree: DegreeCell,
        beside: inout [DegreeCell: SummitTile],
        report: inout BurnPeaksReport
    ) -> SummitTile? {
        if let known = beside[degree] { return known }
        guard let source = tiles[degree]?.source else { return nil }
        let tile = read(source, of: degree, report: &report)
        beside[degree] = tile
        return tile
    }

    private func keep(_ tile: SummitTile, as copy: URL, in report: inout BurnPeaksReport) throws {
        guard tile.isChanged else { return }
        report.cells += tile.raised
        let folder = copy.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try FileTools.write(Data(tile.samples), to: copy)
        } catch {
            throw SummitTileTrouble.unwritten(folder, error)
        }
        let name = copy.lastPathComponent
        if !report.written.contains(name) { report.written.append(name) }
    }

    /// The height to write, or nil for a summit refused.
    private func height(
        of summit: Summit,
        on tile: SummitTile,
        beside: inout [DegreeCell: SummitTile],
        report: inout BurnPeaksReport
    ) -> Int? {
        let cell = tile.cell(at: summit.lat, summit.lon), current = tile.height(cell.row, cell.column)
        // A summit on the sea is misplaced.
        if current <= HGTVoid.highest || current == 0 {
            report.rejected.append((summit.name, summit.ele, nil, current == 0 ? "at sea level" : "void"))
            return nil
        }
        let highest = ground(within: radius, of: summit, on: tile, beside: &beside, report: &report)?.upperBound
        let agreement = SummitAgreement(threshold: threshold, radius: radius)
        let agrees = highest.map {
            agreement.holds(
                summit.ele,
                highest: $0,
                node: {
                    ground(of: summit, on: tile, beside: &beside, report: &report) { _ in (Self.ring, Self.ring) }?
                        .upperBound
                },
                around: { ground(within: $0, of: summit, on: tile, beside: &beside, report: &report) }
            )
        }
        guard agrees == true else {
            report.rejected.append((summit.name, summit.ele, highest, "disagrees with the terrain"))
            return nil
        }
        // Half a metre rounds up, not to the nearest even number.
        return Int(summit.ele.rounded(.toNearestOrAwayFromZero))
    }

    private func ground(
        within metres: Double,
        of summit: Summit,
        on tile: SummitTile,
        beside: inout [DegreeCell: SummitTile],
        report: inout BurnPeaksReport
    ) -> ClosedRange<Int>? {
        ground(of: summit, on: tile, beside: &beside, report: &report) { $0.reach(of: metres, at: summit.lat) }
    }

    /// The lowest and the highest, also on the next tile.
    /// - Parameter reach: the cells each side of the summit.
    private func ground(
        of summit: Summit,
        on tile: SummitTile,
        beside: inout [DegreeCell: SummitTile],
        report: inout BurnPeaksReport,
        reach: (SummitTile) -> (rows: Int, columns: Int)
    ) -> ClosedRange<Int>? {
        let cell = tile.cell(at: summit.lat, summit.lon), here = reach(tile)
        let window = tile.window(around: cell, rows: here.rows, columns: here.columns)
        var found = [tile.ground(in: window)]
        for degree in tile.neighbours(of: window) {
            guard let neighbour = neighbour(degree, beside: &beside, report: &report) else { continue }
            let cell = neighbour.cell(at: summit.lat, summit.lon), there = reach(neighbour)
            found.append(
                neighbour.ground(in: neighbour.window(around: cell, rows: there.rows, columns: there.columns))
            )
        }
        return found.compactMap { $0 }
            .reduce(nil) { all, one in
                min(
                    all?.lowerBound ?? one.lowerBound,
                    one.lowerBound
                )...max(all?.upperBound ?? one.upperBound, one.upperBound)
            }
    }

    /// The cell of a summit and its ring, of the coarsest tile that they reach, so that both tiles
    /// have the same ground at their edge.
    private func square(
        around summit: Summit,
        on tile: SummitTile,
        beside: inout [DegreeCell: SummitTile],
        report: inout BurnPeaksReport
    ) -> SummitSquare {
        func square(on tile: SummitTile) -> SummitSquare {
            let cell = tile.cell(at: summit.lat, summit.lon)
            return tile.square(of: tile.window(around: cell, rows: Self.ring, columns: Self.ring))
        }
        var coarsest = tile
        while true {
            let reached = tile.neighbours(of: tile.window(of: square(on: coarsest)))
                .compactMap { neighbour($0, beside: &beside, report: &report) }
            guard let next = reached.min(by: { $0.n < $1.n }), next.n < coarsest.n else {
                return square(on: coarsest)
            }
            coarsest = next
        }
    }

    private func raise(
        _ summit: Summit,
        to height: Int,
        in square: SummitSquare,
        on tile: inout SummitTile,
        report: inout BurnPeaksReport
    ) {
        let cell = tile.cell(at: summit.lat, summit.lon), current = tile.height(cell.row, cell.column)
        guard tile.raise(tile.window(of: square), to: height) > 0 else {
            report.already += 1
            return
        }
        report.raised += 1
        if height > current { report.gains.append(height - current) }
    }
}
