import Foundation

/// What settles the tiles of 1 relation.
struct RelationRecord {
    var memberNodes: [Int64] = []
    var memberWays: [Int64] = []
    var memberRelations: [Int64] = []
    var directTiles: Set<UInt16> = []
    /// In no input.
    var hasMissingMember = false
    /// Some of it is beyond the map.
    private(set) var leavesTheMap = false
    /// Those of the map that all of it is on.
    private var sides = MapSides.all
    /// mkgmap must see it complete, so its members go along.
    var carriesMembers = false
    /// Multipolygons and boundaries.
    var fillsRings = false

    /// Whether a way of it may cross another tile, or be painted in its band.
    private var isNearAnother = false

    /// Whether its members go along: it may be in several tiles, or be painted in their bands.
    var isCarried: Bool { isSpread || carriesMembers && isNearAnother }

    /// Whether it may be in several tiles, or has a member that is not in its only one.
    var isSpread: Bool {
        carriesMembers && (directTiles.count > 1 || !memberRelations.isEmpty || leavesTheMap && sides.isEmpty)
    }

    mutating func add(_ ref: Int64, kind: OSMMemberKind) {
        switch kind {
        case .node: memberNodes.append(ref)
        case .way: memberWays.append(ref)
        case .relation: memberRelations.append(ref)
        }
    }

    /// - Parameter value: nil for a node in no input.
    mutating func take(node value: UInt16?, named names: AreaNames) {
        guard let value else { return hasMissingMember = true }
        if let sides = AreaNames.sides(of: value) { leave(on: sides) } else { enter(names.areas(value)) }
    }

    mutating func take(way place: WayPlace, named sets: TileSets) {
        switch place {
        case .absent: hasMissingMember = true
        case .beyond(let sides): leave(on: sides)
        case .tile(let tile): enter([tile])
        case .near(let tile):
            enter([tile])
            isNearAnother = true
        case .set(let set):
            enter(sets[set])
            // With 1 tile the rest of the way is beyond the map.
            if sets[set].count < 2 { leavesTheMap = true }
        }
    }

    mutating func take(type: String) {
        fillsRings = type == "multipolygon" || type == "boundary"
        // `restriction:hgv` is for these vehicles only.
        let isRestriction = type.split(separator: ":", maxSplits: 1).first == "restriction"
        carriesMembers = fillsRings || isRestriction || type == "associatedStreet" || type == "street"
    }

    private mutating func enter(_ tiles: [UInt16]) {
        directTiles.formUnion(tiles)
        sides = []
    }

    private mutating func leave(on sides: MapSides) {
        leavesTheMap = true
        self.sides.formIntersection(sides)
    }
}
