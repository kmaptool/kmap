import XCTest

@testable import kmap

final class ElementMatcherTests: MatchTestCase {
    func testAFiveVertexBuildingNamesItsWay() throws {
        // 2 houses sharing a wall.
        let index = try ground(
            nodes: [1, 2, 3, 4, 5, 6],
            ways: [
                (10, [1, 2, 3, 4, 1], [("building", "yes")]),
                (11, [3, 4, 5, 6, 3], [("building", "yes")])
            ]
        )
        XCTAssertEqual(named([1, 2, 3, 4, 1], in: index, ring: true), 10)
        XCTAssertEqual(named([3, 4, 5, 6, 3], in: index, ring: true), 11)
    }

    func testATwoVertexWayIsNamedByItsEdge() throws {
        let index = try ground(
            nodes: [1, 2, 3],
            ways: [
                (10, [1, 2], [("highway", "service")]),
                (11, [2, 3], [("highway", "footway")])
            ]
        )
        XCTAssertEqual(named([1, 2], in: index), 10)
        XCTAssertEqual(named([3, 2], in: index), 11, "written the other way round")
        XCTAssertNil(named([1, 3], in: index), "no such edge")
    }

    func testTwoFieldsSharingAnEdgeAreToldApart() throws {
        // 2 farmland polygons with a long common edge 3...10.
        let a: [Int64] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 1]
        let b: [Int64] = [3, 4, 5, 6, 7, 8, 9, 10, 21, 22, 23, 24, 3]
        let index = try ground(
            nodes: Array(1...24),
            ways: [
                (10, a, [("landuse", "farmland")]),
                (11, b, [("landuse", "farmland")])
            ]
        )
        XCTAssertEqual(named(a, in: index, ring: true), 10)
        XCTAssertEqual(named(b, in: index, ring: true), 11)
    }

    func testAPolygonTracedWholeIsNotConfusedByANeighbourOfAnotherKind() throws {
        let wood: [Int64] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 1]
        let field: [Int64] = [3, 4, 5, 6, 7, 8, 9, 10, 21, 22, 23, 24, 3]
        let index = try ground(
            nodes: Array(1...24),
            ways: [
                (10, wood, [("natural", "wood")]),
                (11, field, [("landuse", "farmland")])
            ]
        )
        XCTAssertEqual(named(wood, in: index, ring: true), 10)
        XCTAssertEqual(named(field, in: index, ring: true), 11)
    }

    func testAHoleIsNotWhatTheFillMeans() throws {
        // A forest multipolygon: a bare outer ring, a lake as its inner.
        let outer: [Int64] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 1]
        let lake: [Int64] = [31, 32, 33, 34, 35, 36, 31]
        let forest = PBFRelation(
            id: 100,
            members: [.init(kind: 1, ref: 10, role: "outer"), .init(kind: 1, ref: 11, role: "inner")],
            tags: [("type", "multipolygon"), ("landuse", "forest")]
        )
        let index = try ground(
            nodes: Array(1...10) + Array(31...36),
            ways: [
                (10, outer, []),
                (11, lake, [("natural", "water")])
            ],
            relations: [forest]
        )
        // mkgmap cuts the fill through the hole: 1 piece traces both rings.
        let piece = Array(outer.dropLast()) + lake + [1]
        XCTAssertEqual(named(piece, in: index, ring: true), 10)
        XCTAssertEqual(
            index.ways.first { $0.id == 10 }?.tags["landuse"],
            "forest",
            "lifted from the relation"
        )
        XCTAssertEqual(named(lake, in: index, ring: true), 11, "the lake itself is still the lake")
    }

    func testAWaySplitSinceTheMapWasMadeIsStillNamed() throws {
        let index = try ground(
            nodes: Array(1...10),
            ways: [
                (10, [1, 2, 3, 4, 5], [("highway", "residential")]),
                (11, [5, 6, 7, 8, 9, 10], [("highway", "residential")])
            ]
        )
        XCTAssertNotNil(named(Array(1...10), in: index))
    }

    func testAWaySplitIntoThingsOfTwoKindsNamesNeither() throws {
        let index = try ground(
            nodes: Array(1...10),
            ways: [
                (10, [1, 2, 3, 4, 5], [("highway", "residential")]),
                (11, [5, 6, 7, 8, 9, 10], [("waterway", "stream")])
            ]
        )
        XCTAssertNil(named(Array(1...10), in: index))
    }

    func testANodeMovedSinceBreaksTheRunNotTheName() throws {
        let index = try ground(
            nodes: Array(1...15) + [91, 92],
            ways: [
                (10, Array(1...15), [("highway", "track")])
            ]
        )
        // 2 nodes moved: no run of half the element is left, but most of it still aligns.
        var drawn: [Int64] = Array(1...15)
        drawn[5] = 91
        drawn[10] = 92
        XCTAssertEqual(named(drawn, in: index), 10)
    }

    func testAWoodCutAroundAGladeIsNotTheGlade() throws {
        let glade: [Int64] = [505, 506, 507, 508, 608, 708, 707, 706, 705, 605, 505]
        // 1 of the pieces that the wood is cut into.
        let piece: [Int64] = [505, 506, 507, 508, 608, 708, 709, 409, 404, 505]
        // The edge of the map goes through the glade.
        let half: [Int64] = [505, 506, 507, 508, 608, 605, 505]
        let nodes = Array(Set(glade + piece)).sorted()
        for way in [glade, glade.reversed()] {
            let index = try ground(nodes: nodes, ways: [(10, way, [("natural", "grassland")])])
            for turned in [false, true] {
                func ring(_ cells: [Int64]) -> [Int64] { turned ? cells.reversed() : cells }
                XCTAssertEqual(named(ring(glade), in: index, ring: true), 10)
                XCTAssertEqual(named(ring(half), in: index, ring: true), 10)
                XCTAssertNil(named(ring(piece), in: index, ring: true))
            }
        }
    }

    func testAHoleIsToldOfWhereARingLiesInIt() throws {
        let glade: [Int64] = [505, 506, 507, 508, 608, 708, 707, 706, 705, 605, 505]
        let piece: [Int64] = [505, 506, 507, 508, 608, 708, 709, 409, 404, 505]
        let nodes = Array(Set(glade + piece)).sorted()
        for (role, drawn, filled) in [("inner", glade, [0]), ("inner", piece, []), ("outer", glade, [Int32]())] {
            let wood = PBFRelation(
                id: 9,
                members: [.init(kind: 1, ref: 10, role: role)],
                tags: [("type", "multipolygon"), ("natural", "wood")]
            )
            let index = try ground(
                nodes: nodes,
                ways: [(10, glade, [("natural", "grassland")])],
                relations: [wood]
            )
            var told: [Int32] = []
            _ = ElementMatcher.ways(of: drawn.map(cell), in: index, ring: true) { told.append($0) }
            XCTAssertEqual(told, filled, "\(role) \(drawn.count)")
        }
    }

    func testARingMayStartAnywhere() throws {
        let index = try ground(
            nodes: Array(1...6),
            ways: [
                (10, [1, 2, 3, 4, 5, 6, 1], [("landuse", "grass")])
            ]
        )
        XCTAssertEqual(named([4, 5, 6, 1, 2, 3, 4], in: index, ring: true), 10)
    }

    func testARunIsCountedInEitherDirection() {
        let way: [UInt64] = [10, 11, 12, 13, 14, 15]
        XCTAssertEqual(ElementMatcher.alignment(of: [11, 12, 13], in: way).longest, 3)
        XCTAssertEqual(
            ElementMatcher.alignment(of: [13, 12, 11], in: way).longest,
            3,
            "mkgmap writes a way whichever way round suits it"
        )
        XCTAssertEqual(ElementMatcher.alignment(of: [11, 99, 13], in: way).longest, 1)
        let turns = [[11, 12, 13], [13, 12, 11], [11, 99, 13]].map { ElementMatcher.alignment(of: $0, in: way).turn }
        XCTAssertEqual(turns, [.same, .opposite, .either])
    }

    func testTheThresholdScalesWithTheElement() {
        XCTAssertEqual(ElementMatcher.threshold(4), 4, "never below the minimum run")
        XCTAssertEqual(ElementMatcher.threshold(20), 10, "half of a long element")
    }

    private func ids(_ cells: [Int64], in index: GroundIndex, ring: Bool = false) -> [Int64] {
        ElementMatcher.ways(of: cells.map(cell), in: index, ring: ring).map { index.ways[Int($0.slot)].id }
    }

    func testALineNamesAllTheWaysThatItJoins() throws {
        let river = [("waterway", "river")]
        let index = try ground(
            nodes: Array(1...30),
            ways: [
                (10, Array(1...6), river), (11, Array(6...20), river), (12, [20, 21, 22], river),
                (13, [6, 7, 8, 9, 10], [("boundary", "administrative")]), (14, [28, 29, 30], river)
            ]
        )
        XCTAssertEqual(ids(Array(1...22), in: index), [11, 10], "2 edges tell nothing")
        XCTAssertEqual(ids(Array(1...6), in: index), [10])
        XCTAssertEqual(ids(Array(6...20).reversed(), in: index), [11], "a border lies on a part of it")
        XCTAssertEqual(ids([24, 25, 26, 27], in: index), [])
    }

    func testAnAreaIsOf1Way() throws {
        let wood = [("natural", "wood")]
        let index = try ground(
            nodes: Array(1...20),
            ways: [
                (10, [1, 2, 3, 4, 5, 6, 1], wood), (11, [3, 4, 5, 6, 7, 8, 3], wood)
            ]
        )
        XCTAssertEqual(ids([1, 2, 3, 4, 5, 6, 1], in: index, ring: true).count, 1)
    }

    func testMostOfTheWayOrMostOfTheElementIsTraced() {
        for (aligned, length, element, isTraced) in [
            (5, 10, 100, true), (4, 10, 100, false), (5, 100, 10, true), (4, 100, 10, false)
        ] {
            let candidate = WayCandidate(slot: 0, aligned: aligned, length: length, whole: false)
            XCTAssertEqual(candidate.isTraced(by: element), isTraced)
        }
    }
}
