import Foundation

/// Into copies of the tiles: the cache is shared, and a raised summit would trace as rings in the
/// contours.
struct SummitHeights: BuildStep {
    let context: BuildContext
    let relief: Relief

    private var root: URL { workDirectory.appendingPathComponent("hgt-peaks", isDirectory: true) }

    /// A copy from an earlier attempt must not shadow the cache: its contours would trace the
    /// raised summits as rings.
    func clear() {
        relief.store.burned([])
        FileTools.removeIfPresent(root)
    }

    func burn(_ extracts: [URL]) {
        guard recipe.demLayer, recipe.fixSummits else { return }
        clear()
        let tiles = tilesBySource()
        guard !tiles.isEmpty else { return }
        let peaks: [BurnPeaks.Peak]
        do {
            peaks = try BurnPeaks.peaks(in: extracts, shouldStop: control.stopAsked)
        } catch {
            guard !control.isCancelled, !Task.isCancelled else { return }
            log.warn("summit heights left out: \(ErrorWords.of(error))")
            return
        }
        var burned: [URL] = []
        for (source, names) in tiles.sorted(by: { $0.key.path < $1.key.path }) {
            let copies = root.appendingPathComponent(source.lastPathComponent, isDirectory: true)
            do {
                var burn = BurnPeaks(extracts: extracts, hgt: source, out: copies)
                burn.tiles = names
                burn.shouldStop = control.stopAsked
                let report = try burn.run(peaks: peaks)
                log.append(
                    "\(report.raised) summit height(s) written into"
                        + " \(report.written.count) tile(s) of \(source.lastPathComponent),"
                        + " \(report.rejected.count) rejected as bad OSM"
                )
                if !report.written.isEmpty { burned.append(copies) }
            } catch {
                guard !control.isCancelled, !Task.isCancelled else { return }
                log.warn("summit heights left out of \(source.lastPathComponent): \(ErrorWords.of(error))")
            }
        }
        relief.store.burned(burned)
    }

    /// Each from the first source that has it, as the DEM layer takes them.
    private func tilesBySource() -> [URL: Set<String>] {
        let sources = relief.store.searchPaths()
        var tiles: [URL: Set<String>] = [:]
        for cell in relief.ground.cells {
            let name = HGTName.of(lat: cell.lat, lon: cell.lon)
            guard let source = sources.first(where: { FileTools.exists($0.appendingPathComponent(name + ".hgt")) })
            else { continue }
            tiles[source, default: []].insert(name)
        }
        return tiles
    }
}
