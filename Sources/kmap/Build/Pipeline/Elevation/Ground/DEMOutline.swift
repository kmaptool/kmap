import Foundation

/// The outline of every region. Past it the map has no relief rather than 0 m, which would cover a
/// neighbouring map's.
struct DEMOutline: Sendable {
    let outlines: RegionOutlines
    let workDirectory: URL

    /// Absent where any region has no outline: the layer then covers the whole tile.
    var file: URL { workDirectory.appendingPathComponent("dem-clip.poly") }

    func write(log: Log) async {
        FileTools.removeIfPresent(file)
        var rings: [[OutlineRing.Point]] = []
        for outline in await outlines.all() {
            guard let outline else { return }
            rings += outline.grounds.map(\.points)
        }
        guard !rings.isEmpty else { return }
        do {
            try FileTools.write(PolyFile.text(name: "kmap-dem", rings: rings), to: file)
        } catch {
            log.warn("could not write the DEM outline — the relief covers each tile whole: \(ErrorWords.of(error))")
        }
    }
}
