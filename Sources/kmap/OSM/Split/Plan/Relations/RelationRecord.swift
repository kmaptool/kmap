import Foundation

/// What settles the tiles of 1 relation.
struct RelationRecord {
    var memberNodes: [Int64] = []
    var memberWays: [Int64] = []
    var memberRelations: [Int64] = []
    var directTiles: Set<UInt16> = []
    var hasMissingMember = false
    /// mkgmap must see it complete, so its members go along.
    var carriesMembers = false
    /// Multipolygons and boundaries.
    var fillsRings = false

    var isSpread: Bool { carriesMembers && (directTiles.count > 1 || !memberRelations.isEmpty) }

    mutating func add(_ ref: Int64, kind: OSMMemberKind) {
        switch kind {
        case .node: memberNodes.append(ref)
        case .way: memberWays.append(ref)
        case .relation: memberRelations.append(ref)
        }
    }

    mutating func take(type: String) {
        fillsRings = type == "multipolygon" || type == "boundary"
        carriesMembers = fillsRings || type == "restriction" || type == "associatedStreet"
    }
}
