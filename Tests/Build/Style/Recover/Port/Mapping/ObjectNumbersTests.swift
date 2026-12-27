import XCTest

@testable import kmap

final class ObjectNumbersTests: PortTestCase {
    func testTheRulesAreReadUpToTheOneThatEnds() throws {
        let rules = try numbers(
            points: """
                shop=* & wifi=yes [0x2f12 resolution 24 continue]
                shop=books [0x2e01 resolution 24]
                shop=* [0x2e02 resolution 24]
                """
        )
        XCTAssertEqual(
            rules.read(.point, ["shop": "books", "wifi": "yes"]).numbers,
            given([0x2f12, 0x2e01], own: 0x2e01)
        )
        XCTAssertEqual(rules.read(.point, ["shop": "toys"]).numbers, given([0x2e02], own: 0x2e02))
        XCTAssertNil(rules.read(.point, ["wifi": "yes"]).numbers)
        XCTAssertNil(rules.read(.line, ["shop": "books"]).numbers)
    }

    func testARoadIsToldByTheFirstRuleThatRoutesIt() throws {
        let lines = """
            highway=* & bridge=yes [0x10e12 resolution 23 continue]
            junction=roundabout [0x0c road_class=3 road_speed=1 resolution 24 continue]
            junction=roundabout [0x10802 resolution 19]
            junction=circular [0x0c road_class=3 road_speed=1 resolution 24 continue]
            highway=* [0x06 road_class=0 road_speed=2 resolution 22]
            """
        let rules = try numbers(lines: lines, points: "")
        let round = rules.read(.line, ["highway": "primary", "junction": "roundabout", "bridge": "yes"])
        XCTAssertEqual([round.road, round.rule], [1, 2])
        let plain = rules.read(.line, ["highway": "primary"])
        XCTAssertEqual([plain.road, plain.rule], [4, 4])
        let twofold = rules.read(.line, ["highway": "primary", "junction": "circular"])
        XCTAssertEqual([twofold.road, twofold.rule], [3, 4])
        XCTAssertNil(rules.read(.line, ["bridge": "yes"]).road)
        XCTAssertNil(rules.read(.polygon, ["highway": "primary"]).road, "a rule for lines makes no road of an area")
    }

    func testActionsAreCarriedOutAsMkgmapDoes() throws {
        let rules = try numbers(
            points: """
                amenity=no {delete amenity}
                amenity=cafe {set kind=food; delete cuisine} [0x01 resolution 24 continue]
                kind=food [0x02 resolution 24]
                cuisine=* [0x03 resolution 24 continue]
                tourism=hotel {set done=yes; delete cuisine} [0x04 resolution 24 continue with_actions]
                cuisine=* [0x05 resolution 24]
                done=yes [0x06 resolution 24]
                tourism=* & done!=yes [0x07 resolution 24]
                amenity=* [0x08 resolution 24]
                """
        )
        // The actions of a plain `continue` are done to a copy.
        XCTAssertEqual(rules.read(.point, ["amenity": "cafe", "cuisine": "x"]).numbers, given([1, 3, 5], own: 5))
        XCTAssertEqual(rules.read(.point, ["tourism": "hotel", "cuisine": "x"]).numbers, given([3, 4, 6], own: 6))
        XCTAssertEqual(rules.read(.point, ["tourism": "motel"]).numbers, given([7], own: 7))
        XCTAssertNil(rules.read(.point, ["amenity": "no"]).numbers)
    }

    func testWhatCannotBeJudgedMakesANumberPossible() throws {
        let rules = try numbers(
            lines: """
                kmap:mark=* [0x01 resolution 24 continue]
                kmap:mark=* & highway=path [0x02 resolution 24 continue]
                highway=path & is_closed()=true [0x03 resolution 24]
                highway=* [0x04 resolution 24]
                """
        )
        XCTAssertEqual(
            rules.read(.line, ["highway": "path"]).numbers,
            RuledNumbers(numbers: [2, 3, 4], own: 4, isCertain: false)
        )
        XCTAssertEqual(rules.read(.line, ["highway": "track"]).numbers, given([4], own: 4))
    }

    func testANumberThatARuleGivesForSureIsCertain() throws {
        let rules = try numbers(
            lines: """
                highway=path & is_closed()=true [0x04 resolution 24]
                highway=* [0x04 resolution 24]
                """
        )
        XCTAssertEqual(rules.read(.line, ["highway": "path"]).numbers, given([4], own: 4))
    }

    func testAnObjectThatLosesItsTagsHasNoNumber() throws {
        let rules = try numbers(
            points: """
                abandoned=yes {deletealltags}
                shop=* [0x2e02 resolution 24]
                """
        )
        XCTAssertEqual(rules.read(.point, ["shop": "toys"]).numbers, given([0x2e02], own: 0x2e02))
        XCTAssertNil(rules.read(.point, ["shop": "toys", "abandoned": "yes"]).numbers)
    }

    func testAnAreaIsMeasured() throws {
        let rules = try numbers(
            polygons: """
                natural=water & area_size()>100 [0x3c resolution 18]
                natural=water [0x41 resolution 22]
                """
        )
        XCTAssertEqual(rules.read(.polygon, ["natural": "water"], area: 200).numbers, given([0x3c], own: 0x3c))
        XCTAssertEqual(rules.read(.polygon, ["natural": "water"], area: 50).numbers, given([0x41], own: 0x41))
        XCTAssertEqual(rules.read(.polygon, ["natural": "water"]).numbers?.isCertain, false)
    }

    func testAnAreaGoesThroughTheRulesForLinesFirst() throws {
        let rules = try numbers(
            lines: """
                abandoned=yes {deletealltags}
                aeroway=taxiway & is_closed()=false [0x01 resolution 24]
                leisure=track {set kind=track} [0x02 resolution 24 continue with_actions]
                barrier=fence {delete landuse} [0x03 resolution 24]
                kmap:mark=* & landuse=farm [0x04 resolution 24]
                man_made=pier & is_closed()=true [0x05 resolution 24]
                barrier=* {delete landuse}
                """,
            polygons: """
                aeroway=taxiway [0x0e resolution 24]
                kind=track [0x30 resolution 24]
                landuse=farm [0x4e resolution 24]
                man_made=pier [0x4f resolution 24]
                """
        )
        for (tags, number, isLine) in [
            (["aeroway": "taxiway"], 0x0e, false), (["aeroway": "taxiway", "abandoned": "yes"], nil, false),
            (["leisure": "track"], 0x30, false), (["landuse": "farm"], 0x4e, false),
            (["landuse": "farm", "barrier": "fence"], 0x4e, true), (["man_made": "pier"], 0x4f, true)
        ] as [([String: String], Int?, Bool)] {
            let read = rules.read(.polygon, tags)
            XCTAssertEqual(read.numbers, number.map { given([$0], own: $0) }, "\(tags)")
            XCTAssertEqual(read.isLine, isLine, "\(tags)")
        }
        XCTAssertFalse(rules.read(.line, ["barrier": "fence"]).isLine, "a line is no area")
    }

    func testTheEdgeOfAnAreaIsALineByAnotherTagOfIts() throws {
        let rules = try numbers(
            lines: """
                barrier=fence | barrier=wall [0x17 resolution 24 continue]
                man_made=pier {set highway=footway}
                highway=footway [0x16 resolution 24 continue]
                boundary=park {set edge=yes} [0x19 resolution 18 continue with_actions]
                kmap:mark=yes [0x1a resolution 24 continue]
                barrier=fence {set seen=yes}
                """,
            polygons: """
                kmap:zone=yes [0x15 resolution 18]
                boundary=park [0x16 resolution 18]
                sport=* [0x18 resolution 18 continue]
                leisure=* [0x17 resolution 18]
                man_made=pier [0x4f resolution 24]
                """
        )
        for (tags, meaning, edges) in [
            (["leisure": "pitch", "barrier": "wall"], "leisure=pitch", [0]),
            (["leisure": "pitch"], "leisure=pitch", []),
            (["leisure": "pitch", "kmap:mark": "yes"], "leisure=pitch", []),
            (["man_made": "pier"], "man_made=pier", []),
            (["man_made": "pier", "highway": "footway"], "highway=footway", [2]),
            // The rule for the area goes by the tag of the line, whatever the meaning.
            (["leisure": "reserve", "boundary": "park"], "leisure=reserve", []),
            (["leisure": "reserve", "boundary": "park", "barrier": "fence"], "leisure=reserve", [0]),
            (["leisure": "pitch", "sport": "golf"], "leisure=pitch", []),
            // A rule for the area that goes by no tag of the map, and none at all.
            (["barrier": "fence", "kmap:zone": "yes"], "barrier=fence", []),
            (["barrier": "fence"], "barrier=fence", []), (["shop": "toys", "barrier": "fence"], "shop=toys", [0])
        ] as [([String: String], String, [Int])] {
            XCTAssertEqual(rules.edges(of: rules.read(.polygon, tags), meaning), edges, "\(tags)")
        }
    }

    func testTheRoadOfAViaFerrataIsNoNumberOfThePath() throws {
        let rules = try numbers(
            lines: """
                highway=path & \(FerrataRules.ownTwin) [0x01 resolution 24 continue]
                highway=path [0x02 resolution 24]
                """
        )
        XCTAssertEqual(rules.read(.line, ["highway": "path"]).numbers, given([2], own: 2))
    }

    private func given(_ numbers: Set<Int>, own: Int) -> RuledNumbers {
        RuledNumbers(numbers: numbers, own: own, isCertain: true)
    }

    private func numbers(lines: String = "", polygons: String = "", points: String = "") throws -> ObjectNumbers {
        ObjectNumbers(directory: try folder(lines: lines, polygons: polygons, points: points))
    }

    func testTheRuleThatEndsTheReadingIsNamed() throws {
        let rules = ObjectNumbers(
            directory: try folder(
                points: "a=b [0x10 resolution 24 continue]\na=b & c=d {name 'x'} [0x11 resolution 24]\n"
            )
        )
        let rule = try XCTUnwrap(rules.read(.point, ["a": "b", "c": "d"]).rule)
        let line = try XCTUnwrap(DefaultRuleLine(file: "points", text: "a=b & c=d {name 'y'} [0x11 resolution 22]"))
        XCTAssertEqual(rules.name(of: rule, .point), RuleName(line))
        XCTAssertNil(rules.read(.point, ["a": "b"]).rule)
    }
}
