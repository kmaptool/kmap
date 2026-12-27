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
        relief.store.burned([:])
        FileTools.removeIfPresent(root)
    }

    func burn(_ extracts: [URL]) {
        guard recipe.demLayer, recipe.fixSummits else { return }
        clear()
        let tiles = tiles()
        guard !tiles.isEmpty else { return }
        let summits: [Summit]
        do {
            summits = try SummitScan.summits(in: extracts, shouldStop: control.stopAsked)
        } catch {
            guard !control.isCancelled, !Task.isCancelled else { return }
            log.warn("summit heights left out: \(ErrorWords.of(error))")
            return
        }
        relief.store.burned(burn(summits, into: tiles))
    }

    /// The copies of a source go together: with some of them the edges of its tiles would differ.
    /// - Returns: the folder of each copy written.
    func burn(_ summits: [Summit], into tiles: [DegreeCell: (source: URL, copy: URL)]) -> [DegreeCell: URL] {
        do {
            let report = try BurnPeaks(extracts: [], tiles: tiles, shouldStop: control.stopAsked).run(summits: summits)
            log.append(
                "\(report.raised) summit height(s) written into \(report.written.count) tile(s),"
                    + " \(report.rejected.count) rejected as bad OSM"
            )
            for trouble in report.troubles { log.warn("summit heights left out: \(ErrorWords.of(trouble))") }
            return tiles.filter { report.written.contains($0.key.tileName) }
                .mapValues { $0.copy.deletingLastPathComponent() }
        } catch {
            guard !control.isCancelled, !Task.isCancelled else { return [:] }
            log.warn("summit heights left out: \(ErrorWords.of(error))")
            FileTools.removeIfPresent(root)
            guard case SummitTileTrouble.unwritten(let folder, _) = error else { return [:] }
            let others = tiles.filter { $0.value.copy.deletingLastPathComponent() != folder }
            return others.isEmpty ? [:] : burn(summits, into: others)
        }
    }

    /// Each from the first source that has it, as the DEM layer takes them. The copies are in a
    /// folder of the same name, which tells their resolution.
    func tiles() -> [DegreeCell: (source: URL, copy: URL)] {
        var tiles: [DegreeCell: (source: URL, copy: URL)] = [:]
        for cell in relief.ground.cells {
            guard let source = relief.store.folder(of: cell) else { continue }
            let copies = root.appendingPathComponent(source.lastPathComponent, isDirectory: true)
            tiles[cell] = (source.appendingPathComponent(cell.tileName), copies.appendingPathComponent(cell.tileName))
        }
        return tiles
    }
}
