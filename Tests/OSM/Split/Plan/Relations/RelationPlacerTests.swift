import XCTest

@testable import kmap

final class RelationPlacerTests: SplitTestCase {
    /// Enough for several windows and every lane.
    func testEveryRelationOfALargeMapIsPlacedAsItWouldBeAlone() {
        let nodes = NodeAreas(expecting: 4), wayTable = IDTable(expecting: 4)
        nodes.table.append(ids: [1, 2, 3, 4], values: [0, 1, 2, 3])
        nodes.table.seal()
        wayTable.append(ids: [10, 11], values: [0, 3])
        wayTable.seal()
        let count = Int64(Workers.besideIO * 2048 * 2 + 777)
        var relations: [Int64: RelationRecord] = [:], expected: [Int64: Set<UInt16>] = [:]
        for id in 0..<count {
            var record = RelationRecord()
            record.take(type: id % 3 == 0 ? "multipolygon" : "route")
            record.memberWays = [10 + id % 2]
            record.memberNodes = [1 + id % 4]
            record.directTiles = [4, UInt16(id % 5)]
            record.hasMissingMember = id % 7 == 0
            relations[id] = record
            if id % 3 != 0 {
                expected[id] = [UInt16(id % 2) * 3, UInt16(id % 4)]
            } else {
                expected[id] = id % 7 == 0 && id % 5 != 4 ? [0, 1, 2, 3, 4] : record.directTiles
            }
        }
        var sets = TileSets()
        let placed = RelationPlacer(
            relations: relations,
            carriedTiles: relations.mapValues(\.directTiles),
            ways: WayTiles(one: wayTable),
            nodes: nodes,
            tileCount: 5
        ).place(naming: &sets)
        XCTAssertEqual(placed.count, Int(count))
        XCTAssertTrue(placed.allSatisfy { Set(sets[$0.value]) == expected[$0.key] })
    }

    func testRelationsInACycleWithAMissingMemberGoToEveryTile() throws {
        // 2 relations on tile 0 contain each other, and 1 of them a missing one.
        for (holder, other) in [(Int64(30), Int64(31)), (31, 30)] {
            let input = try extract(
                "cycle-\(holder).osm.pbf",
                nodes: [(1, 100), (2, 200), (3, 3000), (4, 3100)],
                ways: [(10, [1, 2]), (11, [3, 4])],
                relations: [
                    PBFRelation(
                        id: holder,
                        members: [
                            .init(kind: 1, ref: 10, role: "outer"), .init(kind: 2, ref: other, role: ""),
                            .init(kind: 2, ref: 99, role: "")
                        ],
                        tags: [("type", "multipolygon")]
                    ),
                    PBFRelation(
                        id: other,
                        members: [.init(kind: 1, ref: 10, role: "outer"), .init(kind: 2, ref: holder, role: "")],
                        tags: [("type", "multipolygon")]
                    )
                ]
            )
            let tiles = try splitTiles(inputs: [input], areas: sideBySide)
            XCTAssertEqual(tiles.count, 2)
            for (index, tile) in tiles.enumerated() {
                XCTAssertTrue(tile.relations.contains(30) && tile.relations.contains(31), "tile \(index)")
            }
        }
    }

    func testARelationOfAKindThatCarriesNothingDoesNotDragItsMembersAround() throws {
        let members = [PBFMember(kind: 1, ref: 10, role: "")]
        let input = try extract(
            "route.osm.pbf",
            nodes: [(1, 100), (2, 200), (3, 3000), (4, 3100)],
            ways: [(10, [1, 2]), (11, [3, 4])],
            relations: [
                PBFRelation(
                    id: 20,
                    members: members,
                    tags: [("type", "route"), ("route", "hiking")]
                )
            ]
        )
        let tiles = try splitTiles(inputs: [input], areas: sideBySide)
        XCTAssertFalse(tiles[1].ways.keys.contains(10))
    }

    func testARelationTakesItsMembersTilesItsCarriedOnesOrEvery() {
        func record(_ change: (inout RelationRecord) -> Void) -> RelationRecord {
            var made = RelationRecord()
            change(&made)
            return made
        }
        var sets = TileSets()
        let both = sets.intern([0, 1])
        let wayTable = IDTable(expecting: 4)
        wayTable.append(ids: [10, 11, 12, 13], values: [2, AreaNames.outside, 0, 4])
        wayTable.seal()
        let nodes = NodeAreas(expecting: 4)
        nodes.table.append(ids: [1], values: [3])
        nodes.table.seal()
        let placed = RelationPlacer(
            relations: [
                // Follows a way in 1 tile, a way written further, and a node.
                20: record {
                    $0.memberWays = [10, 11]; $0.memberNodes = [1]; $0.directTiles = [2]
                },
                21: record {
                    $0.carriesMembers = true; $0.directTiles = [0, 1]
                },
                22: record {
                    $0.carriesMembers = true; $0.directTiles = [0, 1]; $0.hasMissingMember = true
                },
                // Nothing of it is in the extract.
                23: record { $0.memberNodes = [9] },
                24: record {
                    $0.carriesMembers = true; $0.memberRelations = [99]
                },
                // Its ways are in 1 tile each, and not the same.
                25: record { $0.memberWays = [12, 13, 10] }
            ],
            carriedTiles: [21: [0, 1, 4], 22: [0, 1]],
            ways: WayTiles(several: [11: both], one: wayTable),
            nodes: nodes,
            tileCount: 5
        ).place(naming: &sets)
        XCTAssertEqual(
            placed.mapValues { sets[$0] },
            [20: [0, 1, 2, 3], 21: [0, 1, 4], 22: [0, 1, 2, 3, 4], 25: [0, 2, 4]]
        )
    }
}
