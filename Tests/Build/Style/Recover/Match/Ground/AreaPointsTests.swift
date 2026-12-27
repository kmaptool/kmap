import XCTest

@testable import kmap

final class AreaPointsTests: MatchTestCase {
    private static let icon = 0x2f0b

    private typealias Way = (id: Int64, refs: [Int64], tags: [(String, String)])

    /// Squares 2 nodes wide, 1 for each corner. `100 * row + column`.
    private func areas(_ kinds: [(String, String)]) -> [Way] {
        kinds.enumerated().map { at, tag in
            let corner = Int64(at * 4 + 1)
            return (corner, [corner, corner + 2, corner + 202, corner + 200, corner], [tag])
        }
    }

    private func count(
        _ ways: [Way],
        points: [UInt64],
        drawn: Set<String> = ["amenity=parking", "amenity=school", "amenity=cafe", "leisure=pitch"]
    ) throws -> AreaPoints {
        let index = try ground(nodes: Set(ways.flatMap(\.refs)).sorted(), ways: ways)
        var found = AreaPoints.count(
            index,
            meanings: index.ways.map { TagMeaning.of($0.tags) },
            points: points.map { ($0, Self.icon) },
            stop: StopFlag()
        )
        found.drawn = drawn
        return found
    }

    private func of(_ found: AreaPoints, _ tag: String) -> [Int]? {
        found.areas[tag].map { [$0.count(nil).told.areas, $0.count(nil).told.pointed] }
    }

    private func absent(_ found: AreaPoints) -> [String] {
        found.absent { _ in nil }.map { tag, pointed in pointed == .none ? tag : "\(tag) \(pointed)" }
    }

    /// Inside the square of a corner.
    private func inside(_ corner: Int64) -> UInt64 { cell(corner + 101) }

    func testAnAreaHasThePointInside() throws {
        let ways = areas(Array(repeating: ("amenity", "parking"), count: 4))
        let found = try count(ways, points: [inside(1), inside(1), inside(5), cell(3), cell(600)])
        XCTAssertEqual(of(found, "amenity=parking"), [4, 2])
        XCTAssertEqual(absent(found), [], "half have one")
        XCTAssertEqual(absent(try count(ways, points: [inside(1)])), ["amenity=parking"])
    }

    /// A reserve over many squares, whose edge falls into them in 2 ways.
    func testALargeAreaIsLookedThroughToItsEdges() throws {
        let far = (0..<200).map { cell(Int64(5000 + $0 * 100 + 50)) }
        for shift in [Int64(0), 100] {
            let ring = [Int64(1), 21, 2021, 2001, 1].map { $0 + shift }
            let ways: [Way] = [(1, ring, [("leisure", "pitch")])]
            for edge in [Int64(102), 120, 1902, 1920] {
                let edge = cell(edge + shift)
                XCTAssertEqual(of(try count(ways, points: far + [edge]), "leisure=pitch"), [1, 1])
                XCTAssertEqual(
                    of(try count(ways, points: [edge]), "leisure=pitch"),
                    [1, 1],
                    "fewer points than squares"
                )
            }
            XCTAssertEqual(of(try count(ways, points: far), "leisure=pitch"), [1, 0])
        }
    }

    /// The letter L around the place.
    func testAPointBesideAnAreaIsNotOfIt() throws {
        let ways: [Way] = [(1, [1, 5, 105, 102, 502, 501, 1], [("amenity", "parking")])]
        for (place, isPointed) in [
            (cell(203), false), (cell(303), false), (GarminGrid.cell(lat: 44.5025, lon: 34.0015), true)
        ] {
            XCTAssertEqual(of(try count(ways, points: [place]), "amenity=parking"), [1, isPointed ? 1 : 0])
        }
    }

    func testOnlyVenuesWithAPictureCount() throws {
        let kinds = [("amenity", "school"), ("leisure", "pitch"), ("amenity", "bench")]
        let found = try count(areas(kinds.flatMap { Array(repeating: $0, count: 5) }), points: [])
        XCTAssertEqual(found.areas.count, 3)
        XCTAssertEqual(absent(found), ["amenity=school"], "kmap has no point for a pitch")
    }

    func testAWayThatIsNotClosedIsNoArea() throws {
        let ways: [Way] = [(1, [1, 3, 203, 201], [("amenity", "parking")])]
        XCTAssertTrue(try count(ways, points: [inside(1)]).areas.isEmpty)
    }

    func testAHoleWithTagsOfItsOwnIsAnArea() throws {
        let ways = areas([("amenity", "parking"), ("amenity", "school")])
        let wood = PBFRelation(
            id: 1,
            members: [
                PBFMember(kind: 1, ref: 1, role: "outer"), PBFMember(kind: 1, ref: 5, role: "inner")
            ],
            tags: [("type", "multipolygon"), ("natural", "wood")]
        )
        let index = try ground(nodes: Set(ways.flatMap(\.refs)).sorted(), ways: ways, relations: [wood])
        let found = AreaPoints.count(
            index,
            meanings: index.ways.map { TagMeaning.of($0.tags) },
            points: [(inside(5), Self.icon)],
            stop: StopFlag()
        )
        XCTAssertEqual(of(found, "amenity=school"), [1, 1])
    }

    func testVenuesWithFewAreasAreToldTogether() throws {
        let few = [("amenity", "parking"), ("amenity", "parking"), ("amenity", "school"), ("amenity", "cafe")]
        XCTAssertEqual(absent(try count(areas(few), points: [])), ["amenity=cafe", "amenity=parking", "amenity=school"])
        XCTAssertEqual(absent(try count(areas(few), points: [inside(1), inside(9)])), [])
        XCTAssertEqual(absent(try count(areas(Array(few.prefix(2))), points: [])), [], "too few in all")
        let many = Array(repeating: ("amenity", "parking"), count: 5) + [("amenity", "school")]
        XCTAssertEqual(absent(try count(areas(many), points: [])), ["amenity=parking"], "1 school tells nothing")
    }

    func testAreasHaveAPointByTheirKind() throws {
        let kinds = Array(repeating: ("amenity", "school"), count: 3) + Array(repeating: ("leisure", "pitch"), count: 3)
        let found = try count(areas(kinds), points: [inside(1), inside(5)])
        for (tag, expected) in [
            ("amenity=school", PointedAreas.all), ("amenity=*", .all), ("leisure=pitch", .none), ("leisure=*", .none),
            ("amenity=cafe", .none)
        ] {
            XCTAssertEqual(found.pointed(tag, by: Self.icon), expected, tag)
        }
        XCTAssertEqual(found.pointed("amenity=school", by: 0x100), .none, "the point of another thing")
        XCTAssertEqual(AreaPoints().pointed("amenity=cafe", by: Self.icon), .all, "as kmap has it")
        XCTAssertEqual(AreaPoints().pointed("man_made=works", by: Self.icon), .none)
    }

    /// As a playground, by the number of its nodes. kmap has points for the venues anyway.
    func testOtherKindsHaveAPointWhereMostOfTheirAreasDo() {
        func present(_ points: AreaPoints, _ pictures: Set<Int>? = [Self.icon]) -> [String: PointedAreas] {
            Dictionary(uniqueKeysWithValues: points.present { _ in pictures }.map { ($0.tag, $0.pointed) })
        }
        let park = "leisure=park"
        XCTAssertEqual(present(.of([park: (Self.icon, 3, 5), "amenity=school": (Self.icon, 5, 5)])), [park: .all])
        XCTAssertEqual(present(.of([park: (Self.icon, 2, 5)])), [:])
        XCTAssertEqual(present(.of([park: (Self.icon, 2, 2)])), [:], "too few")
        XCTAssertEqual(present(.of([park: (Self.icon, 5, 5)]), [1]), [:], "the point of another thing")
        XCTAssertEqual(present(.of([park: (Self.icon, 5, 5)]), nil), [:], "no picture is known")
        XCTAssertEqual(present(.of([park: (Self.icon, 6, 20)], "name", having: 6)), [park: .having("name")])
        XCTAssertEqual(
            present(.of([park: (Self.icon, 14, 20)], "ref", having: 6, isOther: true)),
            [park: .lacking("ref")]
        )
        var hidden = AreaPoints.of([park: (Self.icon, 5, 5)])
        hidden.drawn = []
        XCTAssertEqual(present(hidden), [park: .all], "mapped as areas alone, it has no drawn nodes")
    }

    /// Villages are mapped as a node and as an area.
    func testAreasWithNodesOfTheirOwnNeedNoPoint() {
        for (nodes, expected) in [(0, 1), (2, 1), (3, 0), (5, 0)] {
            let points = AreaPoints.of(["place=village": (Self.icon, 5, 5)], nodes: nodes)
            XCTAssertEqual(points.present { _ in [Self.icon] }.count, expected, "\(nodes)")
            XCTAssertEqual(points.pointed("place=village", by: Self.icon), .all, "a rule of its own is told as before")
        }
    }

    func testNodesOfTheirOwnCountByTheSecondTagToo() {
        let points = AreaPoints.of(["place=village": (Self.icon, 6, 20)], "name", having: 6, nodes: 4)
        XCTAssertTrue(points.present { _ in [Self.icon] }.isEmpty)
    }

    func testANodeOfTheKindInsideIsOfTheArea() throws {
        let ways: [Way] = areas(Array(repeating: ("place", "village"), count: 3))
            .map { (id: $0.id, refs: $0.refs, tags: $0.tags + [("name", "a")]) }
        let index = try ground(
            nodes: Set(ways.flatMap(\.refs)).sorted(),
            ways: ways,
            places: [
                102: ("place", "village"), 106: ("place", "village"), 110: ("place", "hamlet"),
                120: ("a", "b"),
                310: ("place", "village")
            ]
        )
        let found = AreaPoints.count(
            index,
            meanings: index.ways.map { TagMeaning.of($0.tags) },
            points: [inside(1), inside(5), inside(9)].map { ($0, Self.icon) },
            nodes: index.nodes.map { TagMeaning.of($0.tags) },
            stop: StopFlag()
        )
        let tally = try XCTUnwrap(found.areas["place=village"])
        XCTAssertEqual(tally.count([Self.icon]).told, AreaCount(areas: 3, pointed: 3))
        XCTAssertEqual(tally.count([Self.icon], isAlone: true).told, AreaCount(areas: 3, pointed: 1))
        let named = try XCTUnwrap(found.having["place=village"]?["name"])
        XCTAssertEqual(named.count([Self.icon], isAlone: true).told, AreaCount(areas: 3, pointed: 1))
    }

    /// Quarries are mapped as areas alone.
    func testAreasOfAKindWithoutNodesTellOfThemselves() throws {
        let kinds = Array(repeating: ("landuse", "quarry"), count: 3) + Array(repeating: ("leisure", "pitch"), count: 3)
        for (corners, expected) in [([Int64(1), 5, 9], PointedAreas.all), ([1], PointedAreas.none)] {
            let found = try count(areas(kinds), points: corners.map { inside($0) })
            XCTAssertEqual(found.pointed("landuse=quarry", by: Self.icon), expected)
            XCTAssertEqual(found.pointed("landuse=forest", by: Self.icon), .none, "the pitches have none")
        }
    }

    /// Peat workings are quarries and wetlands.
    func testAKindIsAbsentByItsAreasThatHaveTheKeyToo() {
        let points =
            AreaPoints.of(["natural=wetland": (0x6513, 9, 20)], "landuse", having: 8)
            + .of(["natural=wood": (0x640c, 2, 8)], "landuse", having: 2)
        XCTAssertTrue(points.isAbsent(0x640c, from: "natural=wetland", having: "landuse"))
        XCTAssertFalse(points.isAbsent(0x6513, from: "natural=wetland", having: "landuse"))
        XCTAssertFalse(points.isAbsent(0x640c, from: "natural=wetland", having: "leisure"), "there are none")
        XCTAssertFalse(points.isAbsent(0x640c, from: "natural=wood", having: "landuse"))
        XCTAssertTrue(points.isAbsent(0x640c, from: "natural=*", having: "landuse"))
    }

    func testTheCountsOfExtractsAddUp() throws {
        var one = try count(areas([("amenity", "parking"), ("amenity", "parking")]), points: [inside(1)])
        one += try count(areas([("amenity", "parking"), ("amenity", "cafe")]), points: [inside(1)])
        XCTAssertEqual(of(one, "amenity=parking"), [3, 2])
        XCTAssertEqual(of(one, "amenity=cafe"), [1, 0])
    }

    /// Areas with a second tag and without it, and how many of each have the point.
    private func split(_ key: String, _ having: (Int, Int), _ lacking: (Int, Int)) throws -> AreaPoints {
        let ways = areas(Array(repeating: ("amenity", "school"), count: having.0 + lacking.0)).enumerated().map {
            at,
            way in (way.id, way.refs, way.tags + (at < having.0 ? [(key, "\(at)")] : []))
        }
        let pointed = Array(0..<having.1) + Array(having.0..<(having.0 + lacking.1))
        return try count(ways, points: pointed.map { inside(Int64($0 * 4 + 1)) })
    }

    func testASecondTagTellsWhichAreasHaveThePoint() throws {
        for (having, lacking, expected) in [
            ((6, 6), (7, 0), PointedAreas.having("name")), ((6, 0), (7, 7), .lacking("name")),
            // Most of the others are told of.
            ((6, 6), (9, 2), .having("name")), ((6, 6), (19, 6), .none), ((6, 1), (19, 18), .lacking("name")),
            ((6, 1), (19, 16), .all),
            // Too few of a side, or both alike.
            ((5, 5), (9, 0), .none), ((9, 9), (5, 0), .all), ((6, 2), (6, 1), .none), ((6, 6), (6, 5), .all)
        ] {
            let found = try split("name", having, lacking)
            XCTAssertEqual(found.pointed("amenity=school", by: Self.icon), expected, "\(having) \(lacking)")
            XCTAssertEqual(found.pointed("amenity=*", by: Self.icon), expected, "\(having) \(lacking)")
            XCTAssertEqual(found.absent { _ in [Self.icon] }.map(\.pointed), expected == .all ? [] : [expected])
            XCTAssertEqual(found.absent { _ in [1] }.map(\.pointed), [.none])
        }
    }

    /// Numbered buildings: hotels with an icon of their own beside the number, or without it.
    func testAPointOfAnotherTagIsBesideThatOfTheMeaning() {
        let (house, icon) = (0x6402, 0x2b01)
        func found(_ areas: [[Int]], _ meaning: String = "tourism=hotel") -> AreaPoints {
            var tally = AreaTally()
            for numbers in areas { tally.add(numbers) }
            return AreaPoints(areas: [meaning: tally], having: [meaning: ["building": tally]])
        }
        let both = [icon, house].sorted()
        for (areas, pictures, expected) in [
            ([both, both, [house]], Set([icon]), true),
            // No icon is known for what they mean.
            ([both, both, [house]], nil, false),
            ([both, both, [house], [house]], [icon], false), ([both, both], [icon], false),
            // Those without the number do not count.
            ([both, both, [house], [], [], []], [icon], true),
            // That of a cafe in the hotel; the number is the picture of what it means.
            ([both, both, both], [0x2a00], false), ([both, both, both], [icon, house], false)
        ] {
            let isBeside = found(areas).isBesideOthers(house, key: "building") { _ in pictures }
            XCTAssertEqual(isBeside, expected, "\(areas) \(pictures ?? [])")
        }
        XCTAssertFalse(
            found([both, both, both], "building=hotel").isBesideOthers(house, key: "building") { _ in [icon] }
        )
        XCTAssertFalse(found([both, both, both]).isBesideOthers(house, key: "shop") { _ in [icon] })
    }

    func testTheTagThatTellsBestIsTaken() throws {
        let ways = areas(Array(repeating: ("amenity", "school"), count: 14)).enumerated().map { at, way in
            (way.id, way.refs, way.tags + (at < 7 ? [("name", "\(at)")] : []) + (at < 6 ? [("fee", "no")] : []))
        }
        let found = try count(ways, points: (0..<7).map { inside(Int64($0 * 4 + 1)) })
        XCTAssertEqual(found.pointed("amenity=school", by: Self.icon), .having("name"))
    }

    /// An old map of schools: `later` were edited since, the rest is left untouched.
    private func schools(_ before: (Int, Int), later: (Int, Int), _ tag: String = "amenity=school") -> AreaPoints {
        var tally = AreaTally()
        for (count, isLater) in [(before, false), (later, true)] {
            for at in 0..<count.0 { tally.add(at < count.1 ? [Self.icon] : [], isLater: isLater) }
        }
        return AreaPoints(areas: [tag: tally], having: [tag: ["name": tally]])
    }

    func testAreasEditedSinceTellByTheirPointsAndNotByTheLackOfThem() {
        for (before, later, expected) in [
            // 3 of 22 that nobody has touched have a point, and 727 of the rest.
            ((22, 3), (951, 727), PointedAreas.all), ((2, 0), (9, 8), .all),
            // Those without one may be newer than the map.
            ((22, 20), (951, 0), .all), ((22, 3), (951, 100), .none), ((3, 0), (0, 0), .none)
        ] {
            let found = schools(before, later: later)
            XCTAssertEqual(found.pointed("amenity=school", by: Self.icon), expected, "\(before) \(later)")
            XCTAssertEqual(found.absent { _ in [Self.icon] }.map(\.tag), expected == .all ? [] : ["amenity=school"])
            XCTAssertEqual(
                found.isAbsent(Self.icon, from: "amenity=school", having: "name"),
                expected != .all,
                "\(before) \(later)"
            )
        }
    }

    func testAKindWithNoAreaAsOldAsTheMapIsNotSaidToLackThePoint() {
        let few = schools((2, 0), later: (0, 0), "amenity=cafe") + schools((1, 0), later: (0, 0), "shop=mall")
        for (before, absent) in [
            (0, ["amenity=cafe", "shop=mall"]), (1, ["amenity=cafe", "amenity=school", "shop=mall"])
        ] {
            let found = few + schools((before, 0), later: (9, 0))
            XCTAssertEqual(found.absent { _ in nil }.map(\.tag), absent, "\(before)")
            // The house numbers of the schools are no icons.
            let numbered = few + schools((before, 0), later: (9, 9))
            XCTAssertEqual(numbered.absent { $0 == "amenity=school" ? [1] : nil }.map(\.tag), absent, "\(before)")
        }
    }

    func testKindsWithFewAreasAreToldTogetherAlsoByThoseEditedSince() {
        let kinds = ["amenity=cafe", "amenity=school", "shop=mall", "tourism=hotel"]
        for (later, absent) in [((1, 1), []), ((1, 0), kinds)] {
            let found = kinds.reduce(into: AreaPoints()) { $0 += schools((1, 0), later: later, $1) }
            XCTAssertEqual(found.absent { _ in nil }.map(\.tag), absent, "\(later)")
        }
    }

    /// Schools with a name have a point: the 2 sides are told by the same areas.
    func testASecondTagIsToldByTheSameAreasAsTheKind() {
        var named = AreaTally(), all = AreaTally()
        for (count, isNamed, isLater) in [(3, true, false), (9, false, false), (20, true, true), (10, false, true)] {
            for _ in 0..<count {
                all.add(isNamed ? [Self.icon] : [], isLater: isLater)
                if isNamed { named.add([Self.icon], isLater: isLater) }
            }
        }
        let found = AreaPoints(areas: ["amenity=school": all], having: ["amenity=school": ["name": named]])
        XCTAssertEqual(found.pointed("amenity=school", by: Self.icon), .having("name"))
    }

    func testAnAreaEditedSinceTellsNothing() throws {
        let rings: [(id: Int64, refs: [Int64], edited: Int64?)] = [
            (1, [1, 3, 203, 1], nil), (5, [5, 7, 207, 5], 200), (9, [9, 11, 211, 9], 100)
        ]
        let index = try GroundIndex(
            extract: dated(ways: rings),
            frame: BBox(minLon: 33, minLat: 44, maxLon: 35, maxLat: 45)
        )
        for (made, areas) in [(Int64?.none, 3), (100, 2), (99, 1), (200, 3)] {
            let found = AreaPoints.count(
                index,
                meanings: ["a=b", "a=b", "a=b"],
                points: [],
                made: made,
                stop: StopFlag()
            )
            XCTAssertEqual(of(found, "a=b"), [areas, 0])
            XCTAssertEqual(found.having["a=b"]?["highway"]?.count(nil), found.areas["a=b"]?.count(nil))
        }
    }

    /// The condition would not be read by mkgmap.
    func testATagThatARuleCannotNameTellsNothing() throws {
        XCTAssertEqual(try split("a b", (6, 6), (7, 0)).pointed("amenity=school", by: Self.icon), .none)
        XCTAssertEqual(try split("a:b", (6, 6), (7, 0)).pointed("amenity=school", by: Self.icon), .having("a:b"))
    }
}
