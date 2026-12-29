import Foundation

/// The cells of regions, the same for the build and the cost estimate.
enum ElevationFootprint {
    /// An outline may pass this far from a cell and still keep it.
    static let margin = 0.1
    private static let stopEvery = 256

    static func cells(of bbox: BBox) -> [DegreeCell] {
        let snapped = bbox.snappedOutward()
        var cells: [DegreeCell] = []
        var lat = Int(snapped.minLat.rounded(.down))
        while Double(lat) < snapped.maxLat {
            var lon = Int(snapped.minLon.rounded(.down))
            while Double(lon) < snapped.maxLon {
                cells.append(DegreeCell(lat: lat, lon: lon))
                lon += 1
            }
            lat += 1
        }
        return cells
    }

    /// The cells of several boxes, one in 2 of them counted once.
    static func cellCount(of boxes: [BBox]) -> Int {
        let boxes = boxes.filter(\.isValid).map { $0.snappedOutward() }
        guard boxes.count > 1 else { return boxes.first?.demTileCount ?? 0 }
        let around = boxes.reduce(BBox.empty) { $0.union($1) }
        let width = Int(around.maxLon - around.minLon)
        var isIn = [Bool](repeating: false, count: width * Int(around.maxLat - around.minLat))
        var count = 0
        for box in boxes {
            let west = Int(box.minLon - around.minLon), east = Int(box.maxLon - around.minLon)
            for row in Int(box.minLat - around.minLat)..<Int(box.maxLat - around.minLat) {
                for at in (row * width + west)..<(row * width + east) where !isIn[at] {
                    isIn[at] = true
                    count += 1
                }
            }
        }
        return count
    }

    /// Each region's boxes, never the box around them all.
    static func boxCells(of regions: [Region], fallback: BBox = .empty) -> [DegreeCell] {
        var seen = Set<DegreeCell>()
        let boxed = regions.flatMap(cells(of:)).filter { seen.insert($0).inserted }
        return boxed.isEmpty && fallback.isValid ? cells(of: fallback) : boxed
    }

    /// The cells near an outline. A region without one keeps the cells of its boxes and those
    /// beside them.
    static func trim(
        _ all: [DegreeCell],
        to outlines: [(region: Region, outline: RegionOutline?)],
        shouldStop: () -> Bool = { false }
    ) -> [DegreeCell] {
        let rings = outlines.flatMap { $0.outline?.grounds ?? [] }
        let unlined = outlines.filter { $0.outline == nil }.flatMap { cells(of: $0.region) }
        guard !rings.isEmpty || !unlined.isEmpty else { return all }
        let boxed = Set(unlined).intersection(all)
        var kept: [DegreeCell] = []
        for (at, cell) in all.enumerated() {
            if at % stopEvery == 0, shouldStop() { return kept }
            if isBeside(cell, boxed) || rings.contains(where: { $0.touches(box(around: cell)) }) { kept.append(cell) }
        }
        return kept
    }

    /// For the cost estimate; a build trims by `ElevationGround`.
    static func cells(of regions: [Region]) async -> [DegreeCell] {
        let outlines = await RegionOutlines(of: regions, log: Log()).all()
        return trim(boxCells(of: regions), to: Array(zip(regions, outlines)), shouldStop: { Task.isCancelled })
    }

    private static func cells(of region: Region) -> [DegreeCell] { region.boxes.flatMap(cells(of:)) }

    private static func isBeside(_ cell: DegreeCell, _ cells: Set<DegreeCell>) -> Bool {
        !cells.isEmpty
            && (-1...1).contains { north in
                (-1...1).contains { east in cells.contains(cell.offset(north: north, east: east)) }
            }
    }

    private static func box(around cell: DegreeCell) -> BBox {
        BBox(
            minLon: Double(cell.lon) - margin,
            minLat: Double(cell.lat) - margin,
            maxLon: Double(cell.lon) + 1 + margin,
            maxLat: Double(cell.lat) + 1 + margin
        )
    }
}
