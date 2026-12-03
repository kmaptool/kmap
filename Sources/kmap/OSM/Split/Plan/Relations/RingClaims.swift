import Foundation

/// Finds the tiles multipolygons enclose.
struct RingClaims {
    private let relations: [Int64: RelationRecord]
    private let refs: [Int64: [Int64]]
    private let coords: RingCoords
    private let areas: [TileArea]

    /// A tile paints shapes `shapeOverlap` past its frame.
    init(
        relations: [Int64: RelationRecord],
        refs: [Int64: [Int64]],
        coords: RingCoords,
        areas: [TileArea],
        shapeOverlap: Int32
    ) {
        self.relations = relations
        self.refs = refs
        self.coords = coords
        self.areas = areas.map { $0.grown(by: shapeOverlap) }
    }

    func tiles(of ids: [Int64]) -> [Set<UInt16>] {
        Lanes.map(ids.count, lanes: ids.count) { relations[ids[$0]].map(tiles) ?? [] }
    }

    private func tiles(of record: RelationRecord) -> Set<UInt16> {
        let rings = Rings(of: record.memberWays, refs: refs, coords: coords)
        var claimed = record.directTiles
        for (index, area) in areas.enumerated() where !claimed.contains(UInt16(index)) {
            if rings.claims(area) || area.acrossTheSeam.map(rings.claims) == true { claimed.insert(UInt16(index)) }
        }
        return claimed
    }
}
