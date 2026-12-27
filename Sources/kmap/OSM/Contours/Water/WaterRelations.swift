import Foundation

/// The ways of the multipolygons of water, of a block or of the whole file.
struct WaterRelations: OSMSink {
    /// An island by its role.
    typealias Member = (way: Int64, isIsland: Bool)

    let wantedParts: OSMParts = .relations

    var relations: [(id: Int64, members: [Member])] = []
    private var keys = BlockWords<WaterKey>()

    /// Of all the relations, sorted.
    var ways: [Int64] { IDSort.unique(of: [relations.flatMap { $0.members.map(\.way) }]) }

    mutating func begin(_ block: OSMBlock) { keys = BlockWords(WaterTags.keys, in: block.strings) }

    mutating func relation(
        id: Int64,
        memberKinds: ArraySlice<Int32>,
        memberIDs: ArraySlice<Int64>,
        memberRoles: ArraySlice<Int32>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        var isMultipolygon = false, isWater = false
        for (key, value) in zip(keys, values) {
            if let key = self.keys[key] {
                if WaterTags.areWater(key, value: block.text(Int(value))) { isWater = true }
            } else if block.text(Int(key)) == "type" {
                isMultipolygon = block.text(Int(value)) == "multipolygon"
            }
        }
        guard isMultipolygon, isWater else { return }
        let ways = zip(zip(memberKinds, memberIDs), memberRoles)
            .filter { $0.0.0 == OSMMemberKind.way.rawValue }
            .map { (way: $0.0.1, isIsland: block.text(Int($0.1)) == "inner") }
        if !ways.isEmpty { relations.append((id, ways)) }
    }
}
