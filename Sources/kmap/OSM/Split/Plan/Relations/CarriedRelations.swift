import Foundation

/// The relations whose members follow them, and the tiles they go to.
struct CarriedRelations {
    private(set) var ids: [Int64] = []
    /// Those that claim the tiles they enclose.
    private(set) var filling: [Int64] = []
    private(set) var tiles: [Int64: Set<UInt16>] = [:]

    init(among relations: [Int64: RelationRecord]) {
        for (id, record) in relations where record.isSpread {
            ids.append(id)
            tiles[id] = record.directTiles
            if record.fillsRings { filling.append(id) }
        }
    }

    mutating func claim(_ claimed: [Set<UInt16>]) {
        for (id, more) in zip(filling, claimed) { tiles[id] = more }
    }
}
