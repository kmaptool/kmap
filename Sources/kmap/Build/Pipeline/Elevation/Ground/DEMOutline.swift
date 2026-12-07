import Foundation

/// The outline of every region. Past it the map has no relief rather than 0 m, which would cover a
/// neighbouring map's.
struct DEMOutline: Sendable {
    let regions: [Region]
    let workDirectory: URL

    /// Absent where any region has no outline: the layer then covers the whole tile.
    var file: URL { workDirectory.appendingPathComponent("dem-clip.poly") }

    func write(log: Log) async {
        FileTools.removeIfPresent(file)
        var sections: [[(lon: Double, lat: Double)]] = []
        for region in regions {
            guard let rings = await RegionOutline.rings(for: region) else { return }
            sections.append(contentsOf: rings.filter { !$0.subtract }.map(\.points))
        }
        guard !sections.isEmpty else { return }
        do {
            try FileTools.write(RegionOutline.polyText(name: "kmap-dem", sections: sections), to: file)
        } catch {
            log.warn("could not write the DEM outline — the relief covers each tile whole: \(ErrorWords.of(error))")
        }
    }
}
