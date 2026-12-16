import Foundation

struct DensityReader {
    let inputs: SplitInputs
    /// Stand in for a header box round every longitude.
    var outlines: [BBox] = []
    let log: (String) -> Void

    /// A table for each part of the map that stands apart and holds a node.
    func read(report: ProgressReport = .silent) throws -> [DensityTable] {
        let clips = try declaredGround()
        var density = NodeDensity(clips: clips)
        for index in inputs.indices {
            let parts = try inputs.reader(index, reporting: report).readConcurrently { NodeDensity(clips: clips) }
            for part in parts { density.merge(part) }
        }
        let parts = GroundPart.parts(of: clips)
        guard parts.count > 1 else { return density.total > 0 ? [DensityTable(density)] : [] }
        return parts.map { DensityTable(density, in: $0) }.filter { $0.total > 0 }
    }

    /// Empty when an input declares no ground: another's would clip its nodes.
    private func declaredGround() throws -> [GridRect] {
        var boxes: [BBox] = []
        for index in inputs.indices {
            let header = try inputs.reader(index).headerBBox()
            // A box that ends just past 180 deg has a side without cells.
            let sides = header?.sidesOf180.filter { !cells(of: $0).isEmpty } ?? []
            guard let header, !sides.isEmpty else {
                log("\(inputs.urls[index].lastPathComponent) declares no ground, so every node counts")
                return []
            }
            let wholeCircle = MapUnits.spansEveryLongitude(minLon: header.minLon, maxLon: header.maxLon)
            boxes += wholeCircle && !outlines.isEmpty ? outlines : sides
        }
        return boxes.map { box in
            log(String(format: "covers %.4f..%.4f / %.4f..%.4f", box.minLat, box.maxLat, box.minLon, box.maxLon))
            return cells(of: box)
        }
    }

    private func cells(of box: BBox) -> GridRect { GridRect(covering: TileArea(bbox: box)) }
}
