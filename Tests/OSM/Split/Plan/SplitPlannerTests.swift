import XCTest

@testable import kmap

final class SplitPlannerTests: SplitTestCase {
    func testAnObjectWhollyInsideOneTileGoesToThatTileAlone() throws {
        let input = try extract(
            "one.osm.pbf",
            nodes: [(1, 100), (2, 200), (3, 3000), (4, 3100)],
            ways: [(10, [1, 2]), (11, [3, 4])]
        )
        let tiles = try splitTiles(inputs: [input], areas: sideBySide)
        XCTAssertEqual(tiles.count, 2)
        XCTAssertTrue(tiles[0].ways.keys.contains(10))
        XCTAssertFalse(tiles[0].ways.keys.contains(11))
        XCTAssertTrue(tiles[1].ways.keys.contains(11))
        XCTAssertFalse(tiles[1].ways.keys.contains(10))
    }

    /// The neighbour paints the band over what lies there.
    func testAClosedWayInsideTheNeighboursBandGoesToBothTiles() throws {
        let band = TileOverlap.shape / Self.fixtureScale
        let justPast = 2048 + band / 2  // past the line, inside the band
        let input = try extract(
            "band.osm.pbf",
            nodes: [
                (1, justPast), (2, justPast + 10),
                (3, justPast + 20)
            ],
            ways: [(10, [1, 2, 3, 1])]
        )
        let tiles = try splitTiles(inputs: [input], areas: sideBySide)
        XCTAssertEqual(tiles[1].ways[10], [1, 2, 3, 1], "the tile it lies in lost it")
        XCTAssertEqual(
            tiles[0].ways[10],
            [1, 2, 3, 1],
            "the neighbour paints this ground and was not given the shape"
        )
        XCTAssertTrue(
            tiles[0].nodes.isSuperset(of: [1, 2, 3]),
            "the shape arrived without the nodes that draw it"
        )
    }

    func testAMultipolygonInsideTheNeighboursBandGoesToBothTiles() throws {
        let band = TileOverlap.shape / Self.fixtureScale, justPast = 2048 + band / 2, far = 2048 + 2 * band
        func made(_ id: Int64, _ ways: [Int64]) -> PBFRelation {
            let members = ways.map { PBFMember(kind: 1, ref: $0, role: "outer") }
            return PBFRelation(id: id, members: members, tags: [("type", "multipolygon")])
        }
        let input = try extract(
            "bandarea.osm.pbf",
            nodes: [(1, justPast), (2, justPast + 10), (3, justPast + 20), (4, far), (5, far + 10), (6, far + 20)],
            ways: [(10, [1, 2]), (11, [2, 3, 1]), (12, [4, 5]), (13, [5, 6, 4])],
            // The last has a way that is in no input.
            relations: [made(20, [10, 11]), made(21, [12, 13]), made(22, [10, 11, 99])]
        )
        let tiles = try splitTiles(inputs: [input], areas: inARow)
        XCTAssertEqual(tiles.map(\.relations), [[], [20, 22], [20, 21, 22]])
        XCTAssertEqual(Set(tiles[1].ways.keys), [10, 11])
        XCTAssertEqual(tiles[1].nodes, [1, 2, 3])
    }

    /// Way 10 with each of `copies`, in 1 block or in 1 each.
    private func repeated(_ copies: [[Int64]], inBlocks: Bool) throws -> URL {
        let url = path("\(UUID().uuidString).osm.pbf"), writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes(
            [100, 3000, 3100, 3200].enumerated().map {
                PBFNode(id: Int64($0 + 1), lat: degrees(scaled(1024)), lon: degrees(scaled($1)), tags: [])
            }
        )
        let ways = copies.map { PBFWay(id: 10, refs: $0, tags: []) }
        if inBlocks { for way in ways { writer.ways([way]) } } else { writer.ways(ways) }
        try writer.finish()
        return url
    }

    /// Only the first is written with several inputs, and mkgmap takes the last with 1.
    func testTheCopyOfAWayThatCountsIsInEachOfItsTilesWithItsNodes() throws {
        let other = try extract("other.osm.pbf", nodes: [(50, 500)])
        for inBlocks in [false, true] {
            let input = try repeated([[1, 2], [1, 3, 4]], inBlocks: inBlocks)
            for tile in try splitTiles(inputs: [input], areas: sideBySide) {
                XCTAssertTrue(tile.nodes.isSuperset(of: [1, 3, 4]))
            }
            for inputs in [[input, other], [other, input]] {
                for tile in try splitTiles(inputs: inputs, areas: sideBySide) {
                    XCTAssertEqual(tile.ways[10], [1, 2])
                    XCTAssertTrue(tile.nodes.isSuperset(of: [1, 2]))
                }
            }
        }
    }

    /// Way 10 is in the 2nd tile by its last copy.
    func testNoCopyOfAWayIsOutsideTheTilesOfTheOneThatCounts() throws {
        for inBlocks in [false, true] {
            for first: [Int64] in [[1], [1, 2]] {
                let input = try repeated([first, [2, 3, 4]], inBlocks: inBlocks)
                let tiles = try splitTiles(inputs: [input], areas: sideBySide)
                XCTAssertEqual(tiles.map { $0.ways[10] }, [nil, [2, 3, 4]])
            }
        }
    }

    func testAnOpenWayInsideTheNeighboursBandStaysInItsOwnTile() throws {
        let band = TileOverlap.shape / Self.fixtureScale
        let justPast = 2048 + band / 2
        let input = try extract(
            "bandline.osm.pbf",
            nodes: [(1, justPast), (2, justPast + 10)],
            ways: [(10, [1, 2])]
        )
        let tiles = try splitTiles(inputs: [input], areas: sideBySide)
        XCTAssertEqual(tiles[1].ways[10], [1, 2])
        XCTAssertFalse(tiles[0].ways.keys.contains(10), "a line was carried into the band")
        XCTAssertTrue(
            tiles[0].nodes.isDisjoint(with: [1, 2]),
            "a line's nodes were carried into the band"
        )
    }

    func testAWayCrossingTheBorderIsWrittenWholeToBothSides() throws {
        let input = try extract(
            "cross.osm.pbf",
            nodes: [(1, 100), (2, 1000), (3, 3000), (4, 3900)],
            ways: [(10, [1, 2, 3, 4])]
        )
        let tiles = try splitTiles(inputs: [input], areas: sideBySide)
        for (index, tile) in tiles.enumerated() {
            XCTAssertEqual(tile.ways[10], [1, 2, 3, 4], "tile \(index) has the way cut short")
            XCTAssertTrue(
                tile.nodes.isSuperset(of: [1, 2, 3, 4]),
                "tile \(index) is missing nodes of a way it carries"
            )
        }
    }

    func testAWayEndingExactlyOnTheBorderCountsAsCrossingIt() throws {
        let input = try extract(
            "edge.osm.pbf",
            nodes: [(1, 100), (2, 2048)],
            ways: [(10, [1, 2])]
        )
        let tiles = try splitTiles(inputs: [input], areas: sideBySide)
        XCTAssertEqual(tiles[0].ways[10], [1, 2])
        XCTAssertEqual(tiles[1].ways[10], [1, 2])
    }

    func testAWayReachingOutOfTheMapKeepsTheNodesThatAreLeft() throws {
        let input = try extract(
            "fringe.osm.pbf",
            nodes: [(1, 100), (2, 200), (3, 9000)],
            ways: [(10, [1, 2, 3])]
        )
        let tiles = try splitTiles(inputs: [input], areas: sideBySide)
        XCTAssertEqual(tiles[0].ways[10], [1, 2, 3])
        XCTAssertTrue(tiles[0].nodes.contains(3))
    }

    private var inARow: [TileArea] {
        (0..<3).map { area(0, scaled($0 * 1024), scaled(4096), scaled(($0 + 1) * 1024)) }
    }

    func testAWayIsInATileItCrossesWithoutANode() throws {
        let input = try extract(
            "long.osm.pbf",
            nodes: [(1, 100), (2, 200), (3, 2900), (4, 3000)],
            ways: [(10, [1, 2, 3, 4]), (11, [3, 4])],
            relations: [
                PBFRelation(id: 20, members: [.init(kind: 1, ref: 10, role: "")], tags: [("type", "route")]),
                PBFRelation(id: 21, members: [.init(kind: 1, ref: 11, role: "")], tags: [("type", "route")])
            ]
        )
        let tiles = try splitTiles(inputs: [input], areas: inARow)
        for tile in tiles {
            XCTAssertEqual(tile.ways[10], [1, 2, 3, 4])
            XCTAssertTrue(tile.nodes.isSuperset(of: [1, 2, 3, 4]))
            XCTAssertTrue(tile.relations.contains(20))
        }
        XCTAssertEqual(tiles.map { $0.ways[11] != nil }, [false, false, true])
        XCTAssertEqual(tiles.map { $0.relations.contains(21) }, [false, false, true])
    }

    /// The name of the road is on the relation only.
    func testAStreetIsInATileThatItsRoadCrossesWithoutANode() throws {
        let input = try extract(
            "street.osm.pbf",
            nodes: [(1, 100), (2, 2900), (3, 3000)],
            ways: [(10, [1, 2]), (11, [2, 3])],
            relations: [
                PBFRelation(id: 20, members: [.init(kind: 1, ref: 10, role: "street")], tags: [("type", "street")]),
                PBFRelation(id: 21, members: [.init(kind: 1, ref: 11, role: "street")], tags: [("type", "street")])
            ]
        )
        let tiles = try splitTiles(inputs: [input], areas: inARow)
        XCTAssertEqual(tiles.map { $0.relations.contains(20) }, [true, true, true])
        XCTAssertEqual(tiles.map { $0.relations.contains(21) }, [false, false, true])
    }

    func testAWayWithEveryNodeBeyondTheMapIsInTheTilesItCrosses() throws {
        let input = try extract(
            "through.osm.pbf",
            nodes: [(1, 100), (2, 3500), (3, 3600), (4, 1500)],
            ways: [(10, [1, 2]), (11, [2, 3])],
            relations: [
                PBFRelation(id: 20, members: [.init(kind: 1, ref: 10, role: "")], tags: [("type", "route")])
            ]
        )
        let tiles = try splitTiles(inputs: [input], areas: Array(inARow[1...]))
        XCTAssertTrue(tiles.allSatisfy { $0.relations.contains(20) })
        XCTAssertEqual(tiles.map { $0.ways[10] }, [[1, 2], [1, 2]])
        XCTAssertEqual(tiles.map { $0.ways[11] != nil }, [false, false], "beyond the map as a whole")
        XCTAssertTrue(tiles.allSatisfy { $0.nodes.isSuperset(of: [1, 2]) && !$0.nodes.contains(3) })
    }

    func testARelationSpanningTilesIsCarriedToBothWithItsMembers() throws {
        let members = [
            PBFMember(kind: 1, ref: 10, role: "outer"),
            PBFMember(kind: 1, ref: 11, role: "outer")
        ]
        let input = try extract(
            "relation.osm.pbf",
            nodes: [(1, 100), (2, 200), (3, 3000), (4, 3100)],
            ways: [(10, [1, 2]), (11, [3, 4])],
            relations: [
                PBFRelation(
                    id: 20,
                    members: members,
                    tags: [("type", "multipolygon"), ("natural", "water")]
                )
            ]
        )
        let tiles = try splitTiles(inputs: [input], areas: sideBySide)
        for (index, tile) in tiles.enumerated() {
            XCTAssertTrue(tile.relations.contains(20), "tile \(index) lost the relation")
            XCTAssertTrue(tile.ways.keys.contains(10), "tile \(index) lost a member way")
            XCTAssertTrue(tile.ways.keys.contains(11), "tile \(index) lost a member way")
        }
    }

    /// Or mkgmap would close the ring across the tile.
    func testAMultipolygonIn1TileKeepsItsMembersBeyondTheMap() throws {
        let members = [10, 11, 12].map { PBFMember(kind: 1, ref: $0, role: "outer") }
        func made(_ id: Int64, _ members: [PBFMember]) -> PBFRelation {
            PBFRelation(id: id, members: members, tags: [("type", "multipolygon")])
        }
        let input = try extract(
            "beyond.osm.pbf",
            nodes: [(1, 100), (2, 200), (3, 9000), (4, 9100), (5, 9200), (6, 9300)],
            ways: [(10, [1, 2]), (11, [3, 4]), (12, [4, 5]), (13, [5, 6])],
            relations: [made(20, members), made(21, [.init(kind: 1, ref: 13, role: "outer")])]
        )
        let tiles = try splitTiles(inputs: [input], areas: sideBySide)
        XCTAssertTrue(tiles[0].relations.contains(20))
        XCTAssertEqual(Set(tiles[0].ways.keys), [10, 11, 12])
        XCTAssertTrue(tiles[0].nodes.isSuperset(of: [1, 2, 3, 4, 5]))
        XCTAssertFalse(tiles[0].nodes.contains(6))
        XCTAssertFalse(tiles.contains { $0.relations.contains(21) }, "all of it is beyond the map")
    }

    func testAMultipolygonRoundTheMapIsInEveryTile() throws {
        let side = MapUnits.grain * 8, url = path("round.osm.pbf"), writer = try PBFWriter(to: url)
        writer.header()
        let corners = [(-side, -side), (-side, side * 3), (side * 2, side * 3), (side * 2, -side)]
        writer.nodes(
            corners.enumerated().map {
                PBFNode(id: Int64($0 + 1), lat: degrees($1.0), lon: degrees($1.1), tags: [])
            }
        )
        writer.ways([PBFWay(id: 10, refs: [1, 2, 3], tags: []), PBFWay(id: 11, refs: [3, 4, 1], tags: [])])
        let members = [10, 11].map { PBFMember(kind: 1, ref: $0, role: "outer") }
        writer.relations([PBFRelation(id: 20, members: members, tags: [("type", "multipolygon")])])
        try writer.finish()
        let tiles = try splitTiles(inputs: [url], areas: [area(0, 0, side, side), area(0, side, side, side * 2)])
        XCTAssertEqual(tiles.count, 2)
        for tile in tiles {
            XCTAssertTrue(tile.relations.contains(20))
            XCTAssertEqual(Set(tile.ways.keys), [10, 11])
            XCTAssertEqual(tile.nodes, [1, 2, 3, 4])
        }
    }

    func testATileAt180TakesTheGroundJustAcrossTheSeam() throws {
        let half = MapUnits.halfCircle
        let url = path("seam.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header(bbox: BBox(minLon: -180, minLat: -18, maxLon: 180, maxLat: -16))
        let west = MapUnits.degrees(-half + 256), westFar = MapUnits.degrees(-half + 768)
        writer.nodes([
            PBFNode(id: 1, lat: -17.00, lon: west, tags: []),
            PBFNode(id: 2, lat: -17.00, lon: westFar, tags: []),
            PBFNode(id: 3, lat: -17.01, lon: westFar, tags: []),
            PBFNode(id: 4, lat: -17.01, lon: west, tags: []),
            PBFNode(id: 5, lat: -17.02, lon: 180, tags: [("place", "islet")])
        ])
        writer.ways([PBFWay(id: 10, refs: [1, 2, 3, 4, 1], tags: [("natural", "wood")])])
        try writer.finish()
        let rows = (minLat: Int32(-410) << MapUnits.gridShift, maxLat: Int32(-364) << MapUnits.gridShift)
        let tiles = try splitTiles(
            inputs: [url],
            areas: [
                area(rows.minLat, half - 8192, rows.maxLat, half),
                area(rows.minLat, -half, rows.maxLat, -half + 8192)
            ]
        )
        let (east, westTile) = (tiles[0], tiles[1])

        XCTAssertNotNil(east.ways[10], "the wood across the seam reaches the tile at 180 deg")
        for id: Int64 in 1...4 { XCTAssertGreaterThan(east.lons[id] ?? 0, 180, "node \(id) continued past the seam") }
        XCTAssertNotNil(westTile.ways[10])
        for id: Int64 in 1...4 { XCTAssertLessThan(westTile.lons[id] ?? 0, -179.9) }
        XCTAssertEqual(east.lons[5], 180)
        XCTAssertEqual(westTile.lons[5], -180, "a node on the seam is on both sides of it")
    }

    func testThePlanNamesTheTilesOfWhatSpansAndTheNodesThatGoAlong() throws {
        let input = try extract(
            "plan.osm.pbf",
            nodes: [(1, 100), (2, 200), (3, 3900), (4, 4000)],
            ways: [(10, [1, 2]), (11, [2, 3]), (12, [3, 4])]
        )
        let plan = try self.plan([input])
        XCTAssertEqual(plan.wayTiles.mapValues { Array(plan.sets[Int($0)]) }, [11: [0, 1]])
        let cursor = plan.nodeTiles.cursor()
        XCTAssertNil(cursor.index(of: 1))
        XCTAssertEqual(cursor.index(of: 2).map { Array(plan.sets[plan.nodeTiles.set(at: $0)]) }, [0, 1])
        XCTAssertEqual(cursor.index(of: 3).map { Array(plan.sets[plan.nodeTiles.set(at: $0)]) }, [0, 1])
        XCTAssertTrue(plan.relationTiles.isEmpty)
    }

    /// No node of the ring is in the middle tile.
    func testATileEnclosedByARingIsClaimedWithoutANodeInIt() throws {
        let side = MapUnits.grain * 8
        let row = (0..<3).map { area(0, Int32($0) * side, side, Int32($0 + 1) * side) }
        let url = path("ring.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        let corners: [(Int32, Int32)] = [
            (-side, side / 2), (-side, side * 5 / 2), (side * 2, side * 5 / 2), (side * 2, side / 2)
        ]
        let inside: [(Int32, Int32)] = [(side / 2, side / 2), (side / 2, side * 5 / 2)]
        writer.nodes(
            (corners + inside).enumerated().map {
                PBFNode(
                    id: Int64($0.offset + 1),
                    lat: degrees($0.element.0),
                    lon: degrees($0.element.1),
                    tags: []
                )
            }
        )
        writer.ways([
            PBFWay(id: 10, refs: [5, 1, 2, 6], tags: []), PBFWay(id: 11, refs: [6, 3, 4, 5], tags: [])
        ])
        writer.relations([
            PBFRelation(
                id: 20,
                members: [.init(kind: 1, ref: 10, role: "outer"), .init(kind: 1, ref: 11, role: "outer")],
                tags: [("type", "multipolygon")]
            )
        ])
        try writer.finish()
        let plan = try self.plan([url], areas: row)
        XCTAssertEqual(plan.relationTiles[20].map { Array(plan.sets[Int($0)]) }, [0, 1, 2])
        XCTAssertEqual(plan.wayTiles[10].map { Array(plan.sets[Int($0)]) }, [0, 1, 2], "its ways go with it")
    }

    private func plan(_ inputs: [URL], areas: [TileArea]? = nil) throws -> SplitPlan {
        let areas = areas ?? sideBySide
        return try SplitPlanner.plan(
            SplitInputs(inputs),
            nodes: placed(inputs, in: areas),
            areas: areas,
            log: { _ in }
        )
    }

    /// Ways 10, 11 and 12 in 1 tile each of a row of 3, and relations across them.
    func testAWayInSeveralCarriedRelationsGoesWhereAnyOfThemGoesAndSoDoTheirNodes() throws {
        let side = MapUnits.grain * 8
        let row = (0..<3).map { area(0, Int32($0) * side, side, Int32($0 + 1) * side) }
        let url = path("row.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes(
            (1...4).map {
                PBFNode(
                    id: $0,
                    lat: degrees(side / 2),
                    lon: degrees(side / 2 + Int32(($0 - 1) % 3) * side),
                    tags: []
                )
            }
        )
        writer.ways((1...3).map { PBFWay(id: 9 + $0, refs: [$0], tags: []) })
        func restriction(_ id: Int64, _ ways: [Int64], node: Int64) -> PBFRelation {
            let members = ways.map { PBFMember(kind: 1, ref: $0, role: "") }
            return .init(
                id: id,
                members: members + [.init(kind: 0, ref: node, role: "via")],
                tags: [("type", "restriction")]
            )
        }
        writer.relations([restriction(20, [10, 11], node: 4), restriction(21, [10, 12], node: 1)])
        try writer.finish()
        let plan = try self.plan([url], areas: row)
        XCTAssertEqual(plan.wayTiles.mapValues { Array(plan.sets[Int($0)]) }, [10: [0, 1, 2], 11: [0, 1], 12: [0, 2]])
        let cursor = plan.nodeTiles.cursor()
        XCTAssertEqual(cursor.index(of: 1).map { Array(plan.sets[plan.nodeTiles.set(at: $0)]) }, [0, 1, 2])
        XCTAssertEqual(
            cursor.index(of: 4).map { Array(plan.sets[plan.nodeTiles.set(at: $0)]) },
            [0, 1],
            "a member node"
        )
    }
}
