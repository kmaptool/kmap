import XCTest

@testable import kmap

final class GroundCensusTests: MatchTestCase {
    private typealias Way = (id: Int64, refs: [Int64], tags: [(String, String)])

    func testALineIsDrawnWhereAPlaceOfItsOwnIs() throws {
        // The path ends at a road, whose place is drawn by the road.
        let ground = try index([
            way(1, "highway=road", [1, 2, 3]), way(2, "highway=path", [2, 102, 302]),
            way(3, "highway=path", [104, 105])
        ])
        let drawn = try lines(counts(ground, drawing: [(.line, [1, 2, 3])]))
        XCTAssertEqual(drawn["highway=road"].map(told), [1, 0])
        XCTAssertEqual(drawn["highway=path"].map(told), [0, 2])
        let both = try lines(counts(ground, drawing: [(.line, [1, 2, 3]), (.line, [2, 302])]))
        XCTAssertEqual(both["highway=path"].map(told), [1, 1])
        XCTAssertEqual(
            both["highway=path"]?.present.extent ?? 0,
            GarminGrid.length(of: ground.ways[1].cells),
            accuracy: 1
        )
    }

    func testAWayWithNoPlaceOfItsOwnTellsNothing() throws {
        // Both ends and the bend of the short one are the roads'.
        let ground = try index([
            way(1, "highway=road", [1, 101, 201]), way(2, "highway=road", [3, 103, 203]),
            way(3, "highway=path", [101, 103])
        ])
        let drawn = try lines(counts(ground, drawing: [(.line, [1, 101, 201])]))
        XCTAssertNil(drawn["highway=path"])
        XCTAssertEqual(drawn["highway=road"].map(told), [1, 1])
    }

    func testARingWithOtherVerticesKeptIsDrawn() throws {
        // The map kept 5, which is no key vertex.
        let ground = try index([way(1, "highway=road", [1, 5, 409, 405, 301, 1])])
        XCTAssertFalse(KeyVertices(ground.ways[0].cells).cells.contains(cell(5)))
        XCTAssertEqual(try lines(counts(ground, drawing: [(.line, [5, 405])]))["highway=road"].map(told), [1, 0])
    }

    func testAPlaceOfAnotherIsNotTakenForAVertexOfItsOwn() throws {
        // Of the ring only a crossing is drawn, by the road over it.
        let ground = try index([
            way(1, "highway=path", [1, 5, 409, 405, 301, 1]), way(2, "highway=road", [5, 95])
        ])
        let drawn = try lines(counts(ground, drawing: [(.line, [5, 95])]))
        XCTAssertEqual(drawn["highway=path"].map(told), [0, 1])
    }

    func testBeyondTheMapNothingIsTold() throws {
        // 35 km off the only element.
        let ground = try index([way(1, "highway=road", [30_001, 30_002])])
        XCTAssertTrue(try counts(ground, drawing: [(.line, [1, 2])]).values.allSatisfy(\.isEmpty))
    }

    func testAnObjectEditedAfterTheMapWasMadeTellsNothing() throws {
        let ground = try GroundIndex(
            extract: dated(ways: [(1, [1, 2], 100), (2, [5, 6], 101), (3, [101, 102], nil)]),
            frame: BBox(minLon: 33, minLat: 44, maxLon: 35, maxLat: 45)
        )
        let drawing: [(ElementKind, [Int64])] = [(.point, [1])]
        XCTAssertEqual(try lines(counts(ground, made: 100, drawing: drawing))["highway=road"].map(told), [0, 2])
        XCTAssertEqual(try lines(counts(ground, drawing: drawing))["highway=road"].map(told), [0, 3])
    }

    func testAreasComeOfRingsThatNoLineEnds() throws {
        let ground = try index([
            way(1, "natural=wood", [1, 5, 405, 1]), way(2, "natural=wood", [21, 25, 425]),
            (3, [41, 45, 445, 41], [("natural", "wood"), ("highway", "road")])
        ])
        let found = try counts(ground, drawing: [(.area, [1, 5, 405]), (.area, [41, 45, 445])])
        XCTAssertEqual(found[.polygon]?.values.map(told), [[1, 0]], "neither the open way nor the ring road")
    }

    /// The edge is the wood's too: an area is there where a ring lies in it.
    func testAnAreaInAHoleIsDrawnWhereTheHoleIsFilled() throws {
        let wood = PBFRelation(
            id: 9,
            members: [.init(kind: 1, ref: 1, role: "inner")],
            tags: [("type", "multipolygon"), ("natural", "wood")]
        )
        let hole: [Int64] = [1, 5, 405, 1]
        let ground = try index([way(1, "natural=wood", hole)], relations: [wood])
        for (edge, filled, expected) in [
            (hole, Set<Int64>([1]), [[1, 0]]), (hole, [], [[0, 1]]), (hole, [2], [[0, 1]]), ([1, 5], [], []),
            ([1, 5], [1], [[1, 0]]),
            // Off the ground that the map covers.
            ([9001, 9002], [], []), ([9001, 9002], [1], [])
        ] {
            let found = try counts(ground, drawing: [(.area, edge)], filled: filled)[.polygon] ?? [:]
            XCTAssertEqual(found.values.map(told), expected, "\(edge) \(filled)")
        }
    }

    /// What is beside a hole has places of its own only off its edge.
    func testAHoleOwnsNoPlace() throws {
        let wood = PBFRelation(
            id: 9,
            members: [.init(kind: 1, ref: 1, role: "inner")],
            tags: [("type", "multipolygon"), ("natural", "wood")]
        )
        let ground = try index(
            [way(1, "natural=wood", [1, 5, 405, 1]), way(2, "natural=wood", [5, 9, 409, 405, 5])],
            relations: [wood]
        )
        let found = try counts(ground, drawing: [(.area, [1, 5, 405, 1])])[.polygon] ?? [:]
        XCTAssertEqual(found.values.reduce(GroundCount(), +).present.count, 0)
        XCTAssertEqual(found.values.reduce(GroundCount(), +).absent.count, 2)
    }

    func testAPieceOfAnEdgeTellsWhereFewAreasAreWhole() throws {
        let pieces = (0..<4).map { way(10 + $0, "natural=wood", [20 + $0, 120 + $0, 220 + $0]) }
        let woods = pieces.map {
            PBFRelation(
                id: 50 + $0.id,
                members: [.init(kind: 1, ref: $0.id, role: "outer")],
                tags: [("type", "multipolygon"), ("natural", "wood")]
            )
        }
        for (whole, expected) in [(2, [4, 2]), (3, [0, 3])] {
            let rings = (0..<Int64(whole)).map {
                way(1 + $0, "natural=wood", [1 + 4 * $0, 3 + 4 * $0, 403 + 4 * $0, 1 + 4 * $0])
            }
            let ground = try index(rings + pieces, relations: woods)
            // A line at a corner of each ring, as only what the map covers is counted.
            let beside = rings.flatMap(\.refs).map { (ElementKind.line, [$0]) }
            let found = try counts(ground, drawing: pieces.map { (.area, $0.refs) } + beside)[.polygon] ?? [:]
            XCTAssertEqual(told(found.values.reduce(GroundCount(), +)), expected, "\(whole)")
        }
    }

    /// Which of the 2 areas the map draws there is not known.
    func testAnEdgeOfTwoAreasTellsNothing() throws {
        for (around, count) in [("water", 0), ("wood", 1)] {
            let other = PBFRelation(
                id: 9,
                members: [.init(kind: 1, ref: 1, role: "outer")],
                tags: [("type", "multipolygon"), ("natural", around)]
            )
            let ground = try index([way(1, "natural=wood", [1, 5, 405, 1])], relations: [other])
            XCTAssertEqual(ground.ways.map(\.isTwofold), [count == 0])
            XCTAssertEqual(try counts(ground, drawing: [(.line, [1])])[.polygon]?.count, count, around)
        }
    }

    func testAPointIsDrawnAtItsPlace() throws {
        let ground = try GroundIndex(
            extract: shops([1, 2, 3]),
            frame: BBox(minLon: 33, minLat: 44, maxLon: 35, maxLat: 45)
        )
        let found = try counts(ground, drawing: [(.point, [2]), (.line, [3, 4])])
        XCTAssertEqual(found[.point]?.values.map(told), [[1, 2]])
    }

    /// Both kinds have 1 number.
    func testAPlaceSharedWithAnotherKindTellsNothing() throws {
        let ground = try index([way(1, "highway=road", [1, 101]), way(2, "highway=lane", [101, 201])])
        let drawn = try lines(counts(ground, drawing: [(.line, [1, 101])]))
        XCTAssertEqual(drawn["highway=road"].map(told), [1, 0])
        XCTAssertEqual(drawn["highway=lane"].map(told), [0, 1])
    }

    func testObjectsAreCountedByTheRuleThatDrawsThem() throws {
        let ground = try index([way(1, "highway=road", [1, 2]), way(2, "highway=lane", [5, 6])])
        let kinds = try counts(ground, drawing: [(.line, [1, 2])])[.line]?.keys.map { ($0.tag, $0.rule) }
        XCTAssertEqual(kinds.map { Dictionary(uniqueKeysWithValues: $0) }, ["highway=road": 0, "highway=lane": 1])
    }

    func testAnObjectOfAnEarlierExtractIsNotCountedButHasItsPlaces() throws {
        let ground = try index([
            way(1, "highway=road", [1, 2]), way(2, "highway=path", [2, 3]), way(3, "highway=path", [2, 2])
        ])
        let census = census(dump([(.line, [1, 2])]), try numbers())
        let found = lines(
            census.counts(
                ground,
                ways: [nil, "highway=path", "highway=path"],
                nodes: [],
                filledHoles: [],
                stop: StopFlag()
            )
        )
        XCTAssertNil(found["highway=road"])
        XCTAssertEqual(found["highway=path"].map(told), [0, 1])
    }

    func testAnObjectWhoseNumberIsNotSureTellsNothing() throws {
        let ground = try index([way(1, "highway=bridleway", [1, 2]), way(2, "highway=road", [5, 6])])
        let found = lines(try counts(ground, drawing: [(.line, [1, 2]), (.line, [5, 6])]))
        XCTAssertEqual(found.keys.sorted(), ["highway=road"])
    }

    func testARaisedStopEndsTheCount() throws {
        let stop = StopFlag()
        stop.raise()
        let census = census(dump([(.line, [1, 2])]), try numbers())
        let ground = try index([way(1, "highway=road", [1, 2])])
        XCTAssertTrue(census.counts(ground, ways: ["highway=road"], nodes: [], filledHoles: [], stop: stop).isEmpty)
    }

    /// The map's own rule for a fence may end the reading, whatever is inside.
    func testAreasAlongALineThatTakesThemTellNothing() throws {
        let rings = (0..<6).map { [1 + 4 * $0, 3 + 4 * $0, 403 + 4 * $0, 1 + 4 * $0] as [Int64] }
        func counted(_ tags: [String], drawn: Range<Int>) throws -> [String: [Int]] {
            let ground = try index(tags.indices.map { way(Int64($0) + 1, tags[$0], rings[$0]) })
            // A line along each, as only what the map covers is counted.
            let along = rings.map { (ElementKind.line, $0) }
            let found = try counts(ground, drawing: drawn.map { (.area, rings[$0]) } + along)[.polygon] ?? [:]
            return found.reduce(into: [:]) { $0[$1.key.tag] = told($1.value) }
        }
        let wood = "natural=wood", fenced = "natural=wood barrier=fence", farm = "landuse=farm barrier=fence"
        XCTAssertEqual(try counted([wood, wood, fenced, fenced, fenced], drawn: 0..<2), [wood: [2, 0]])
        XCTAssertEqual(
            try counted([wood, fenced, farm, farm, farm], drawn: 0..<2),
            [wood: [1, 0], "landuse=farm": [0, 3]],
            "of whatever kinds, but a kind that has no others is not seen to be drawn"
        )
        XCTAssertEqual(try counted([wood, fenced, fenced, fenced], drawn: 0..<0), [wood: [0, 4]], "nor is this one")
        XCTAssertEqual(
            try counted([wood, wood, wood, fenced, fenced, fenced], drawn: 0..<0),
            [wood: [0, 3]],
            "the others are enough"
        )
        XCTAssertEqual(
            try counted([fenced, fenced, fenced, farm, farm, farm], drawn: 0..<3),
            [wood: [3, 0], "landuse=farm": [0, 3]],
            "a line that takes no more than half goes on"
        )
        XCTAssertEqual(try counted([wood, fenced, fenced], drawn: 0..<1), [wood: [1, 2]], "too few to tell")
        let lined = "natural=wood leaf=yes"
        XCTAssertEqual(try counted([wood, lined, lined, lined], drawn: 0..<1), [wood: [1, 3]], "the line is the wood's")
    }

    /// The drawn and the left out.
    private func told(_ count: GroundCount) -> [Int] { [count.present.count, count.absent.count] }

    private func lines(_ counts: GroundCensus.Counts) -> [String: GroundCount] {
        (counts[.line] ?? [:]).reduce(into: [:]) { $0[$1.key.tag] = $1.value }
    }

    private func way(_ id: Int64, _ tag: String, _ refs: [Int64]) -> Way {
        let pairs = tag.split(separator: " ").map { $0.split(separator: "=").map(String.init) }
        return (id, refs, pairs.map { ($0[0], $0[1]) })
    }

    private func index(_ ways: [Way], relations: [PBFRelation] = []) throws -> GroundIndex {
        try ground(nodes: Set(ways.flatMap(\.refs)).sorted(), ways: ways, relations: relations)
    }

    private func shops(_ nodes: [Int64]) throws -> URL {
        let url = folder.appendingPathComponent("shops.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes(nodes.map { PBFNode(id: $0, lat: spot($0).lat, lon: spot($0).lon, tags: [("shop", "toys")]) })
        try writer.finish()
        return url
    }

    private func numbers() throws -> ObjectNumbers {
        for (kind, rules) in [
            (
                "lines",
                """
                highway=road [0x01 road_class=0 road_speed=1 resolution 20]
                highway=lane [0x01 resolution 22]
                highway=path [0x02 resolution 22]
                highway=bridleway & is_closed()=true [0x03 resolution 22]
                highway=track [0x0a resolution 22]
                barrier=* [0x17 resolution 24 continue]
                natural=wood & leaf=* [0x18 resolution 24 continue]

                """
            ),
            ("polygons", "natural=wood [0x50 resolution 18]\nlanduse=farm [0x4e resolution 18]\n"),
            ("points", "shop=* [0x2e00 resolution 24]\n")
        ] {
            try rules.write(to: folder.appendingPathComponent(kind), atomically: true, encoding: .utf8)
        }
        return ObjectNumbers(directory: folder)
    }

    private func counts(
        _ ground: GroundIndex,
        made: Int64? = nil,
        drawing elements: [(ElementKind, [Int64])],
        filled: Set<Int64> = []
    ) throws -> GroundCensus.Counts {
        census(dump(elements), try numbers(), made: made).counts(
            ground,
            ways: ground.ways.map { TagMeaning.of($0.tags) },
            nodes: ground.nodes.map { TagMeaning.of($0.tags) },
            filledHoles: filled,
            stop: StopFlag()
        )
    }

    private func census(_ dump: ElementDump, _ numbers: ObjectNumbers, made: Int64? = nil) -> GroundCensus {
        GroundCensus(dump, numbers, covered: CoveredGround(dump), made: made)
    }

    private func dump(_ elements: [(ElementKind, [Int64])]) -> ElementDump {
        var dump = ElementDump()
        for (kind, spots) in elements {
            dump.elements.append(
                DumpedElement(kind: kind, type: 0x100, from: Int32(dump.cells.count), count: Int32(spots.count))
            )
            dump.cells += spots.map(cell)
            dump.resolutions.append(24)
        }
        return dump
    }

    func testAnObjectNamesTheRulesThatDrawItAndGoOn() throws {
        try FileTools.write(
            "highway=* [0x04 resolution 20 continue]\nhighway=road [0x01 resolution 20]\n",
            to: folder.appendingPathComponent("lines")
        )
        let ground = try index([way(1, "highway=road", [1, 2]), way(2, "highway=lane", [5, 6])])
        let found = census(dump([(.line, [1, 2])]), ObjectNumbers(directory: folder)).counts(
            ground,
            ways: ground.ways.map { TagMeaning.of($0.tags) },
            nodes: [],
            filledHoles: [],
            stop: StopFlag()
        )
        XCTAssertEqual(
            Set((found[.line] ?? [:]).keys.map { [$0.passed, [$0.rule ?? -1]] }),
            [[[0], [1]], [[0], [-1]]]
        )
    }

    func testSquaresAreCountedApartFromRoads() throws {
        let ground = try index([
            way(1, "highway=road", [1, 2]), way(2, "highway=road area=yes", [5, 9, 409, 5]),
            way(3, "highway=track area=yes", [11, 15, 415, 11]), way(4, "highway=road", [13, 17, 417, 13])
        ])
        let kinds = try XCTUnwrap(try counts(ground, drawing: [(.line, [1, 2])])[.line])
        let roads = kinds.filter { $0.key.tag == "highway=road" }
        XCTAssertEqual(roads.first { $0.key.isSquare }.map { told($0.value) }, [0, 1])
        XCTAssertEqual(roads.first { !$0.key.isSquare }.map { told($0.value) }, [1, 1], "a loop is a street")
        XCTAssertEqual(kinds.keys.first { $0.tag == "highway=track" }?.isSquare, false, "no road by its rule")
    }
}
