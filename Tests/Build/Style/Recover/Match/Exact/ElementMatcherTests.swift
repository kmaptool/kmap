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
        let forest = PBFWriter.Relation(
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
    }

    func testTheThresholdScalesWithTheElement() {
        XCTAssertEqual(ElementMatcher.threshold(4), 4, "never below the minimum run")
        XCTAssertEqual(ElementMatcher.threshold(20), 10, "half of a long element")
    }
}
