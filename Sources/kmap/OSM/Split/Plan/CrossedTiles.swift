import Foundation

/// Finds the tiles that a way crosses or encloses without a node in them.
struct CrossedTiles {
    /// The other tiles for the ways in a set of tiles.
    private struct Others {
        /// Those that the box round the set meets: a way in it may cross them.
        var met: [Int] = []
        /// Whether one is in the box as a whole: a ring may enclose it.
        var isAnyInside = false
    }

    private let areas: [TileArea]
    /// A tile paints shapes `shapeOverlap` past its frame.
    private let shapeAreas: [TileArea]
    /// By the number of the set.
    private let others: [Others]

    init(areas: [TileArea], shapeOverlap: Int32, sets: TileSets) {
        self.areas = areas
        shapeAreas = areas.map { $0.grown(by: shapeOverlap) }
        others = Lanes.map(sets.count, lanes: Machine.workers) { [shapeAreas] set in
            let tiles = sets[Int32(set)].map(Int.init)
            guard let first = tiles.first else { return Others() }
            // On the side of the first tile, so that a way across 180 deg has a narrow box too.
            let centre = areas[first].centre
            let box = tiles.reduce(areas[first]) { $0.union(areas[$1].shifted(toSee: centre)) }
            var others = Others()
            for index in areas.indices
            where !tiles.contains(index) && shapeAreas[index].shifted(toSee: centre).meets(box) {
                others.met.append(index)
                if box.encloses(areas[index].shifted(toSee: centre)) { others.isAnyInside = true }
            }
            return others
        }
    }

    /// The nodes whose places decide. None for a way that crosses no more tiles.
    /// - Parameter set: the number of the tiles of the way.
    func nodes(of span: WaySpan, in set: Int32, refs: [Int64]) -> [Int64] {
        if mayEnclose(span, set) { return refs }
        guard span.leavesTheMap || !others[Int(set)].met.isEmpty else { return [] }
        return span.jumps.flatMap { [$0.from, $0.to] }
    }

    /// Those that are not among the tiles of the way yet.
    func tiles(of span: WaySpan, in set: Int32, refs: [Int64], coords: RingCoords) -> Set<UInt16> {
        let segments = span.jumps.compactMap { jump in
            coords[jump.from].flatMap { from in coords[jump.to].map { (from, Self.point($0, near: from.lon)) } }
        }
        let ring = mayEnclose(span, set) ? refs.compactMap { coords[$0] } : []
        guard !segments.isEmpty || !ring.isEmpty else { return [] }
        let filled = Rings(closed: ring.isEmpty ? [] : [ring]), grounds = span.isShape ? shapeAreas : areas
        var crossed: Set<UInt16> = []
        for index in span.leavesTheMap ? Array(areas.indices) : others[Int(set)].met
        where !span.tiles.contains(UInt16(index)) {
            let area = grounds[index]
            let isMet = segments.contains { from, to in
                area.shifted(toSee: from).isMet(bySegmentFrom: from, to: to)
            }
            if isMet || filled.claims(area) { crossed.insert(UInt16(index)) }
        }
        return crossed
    }

    /// A ring is in the box round its tiles, and so is what it encloses.
    private func mayEnclose(_ span: WaySpan, _ set: Int32) -> Bool {
        span.isWideRing && (span.leavesTheMap || others[Int(set)].isAnyInside)
    }

    private static func point(_ point: MapPoint, near lon: Int32) -> MapPoint {
        MapPoint(lat: point.lat, lon: MapUnits.nearSide(point.lon, of: lon))
    }
}
