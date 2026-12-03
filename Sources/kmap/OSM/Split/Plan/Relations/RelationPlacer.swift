import Foundation

/// Decides which tiles every relation is written to.
struct RelationPlacer {
    private typealias Held = (id: Int64, record: RelationRecord)

    /// Fewer are not worth a thread.
    private static let leastPerLane = 2048
    /// Relations placed at a time: their answers are held until they are named.
    private static let window = Machine.workers * leastPerLane

    let relations: [Int64: RelationRecord]
    let carriedTiles: [Int64: Set<UInt16>]
    let ways: WayTiles
    let nodes: NodeAreas
    let tileCount: Int

    func place(naming sets: inout TileSets) -> [Int64: Int32] {
        var placed: [Int64: Int32] = [:]
        // Worked out only for a map that asks.
        var incomplete: IncompleteRelations?
        var held: [Held] = []
        for (at, (id, record)) in relations.enumerated() {
            held.append((id, record))
            guard held.count == Self.window || at == relations.count - 1 else { continue }
            if incomplete == nil, held.contains(where: \.record.isSpread) {
                incomplete = IncompleteRelations(among: relations)
            }
            for ((id, _), tiles) in zip(held, tiles(of: held, sets: sets, incomplete: incomplete)) where !tiles.isEmpty
            {
                placed[id] = sets.intern(tiles)
            }
            held.removeAll(keepingCapacity: true)
        }
        return placed
    }

    private func tiles(of held: [Held], sets: TileSets, incomplete: IncompleteRelations?) -> [Set<UInt16>] {
        let everyTile = Set((0..<tileCount).map { UInt16($0) })
        let lanes = max(1, min(Machine.workers, held.count / Self.leastPerLane))
        return Lanes.map(held.count, lanes: lanes) { at -> Set<UInt16> in
            let (id, record) = held[at]
            // With no member in the extract nothing says where it goes.
            if record.directTiles.isEmpty { return [] }
            if !record.carriesMembers { return followed(record, sets: sets) }
            if record.isSpread, incomplete?.contains(id) == true { return everyTile }
            return carriedTiles[id] ?? record.directTiles
        }
    }

    private func followed(_ record: RelationRecord, sets: TileSets) -> Set<UInt16> {
        var tiles: Set<UInt16> = []
        for way in record.memberWays { _ = ways.insert(tilesOf: way, into: &tiles, named: sets) }
        for node in record.memberNodes { tiles.formUnion(nodes.areas(ofNode: node) ?? []) }
        return tiles
    }
}
