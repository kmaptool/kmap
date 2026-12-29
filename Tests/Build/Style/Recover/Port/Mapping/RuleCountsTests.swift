import XCTest

@testable import kmap

final class RuleCountsTests: PortTestCase {
    private func counts(
        _ rules: String,
        _ objects: [([String: String], GroundCount)]
    ) throws -> (DefaultRuleBook, RuleCounts) {
        let folder = try folder(points: rules + "\n")
        return (DefaultRuleBookReader.book(from: folder), RuleCounts.of(objects, .point, in: folder))
    }

    func testRulesOfOneNumberAreCountedApart() throws {
        let (rules, counts) = try counts(
            "natural=peak & name=* [0x6616 resolution 22]\nnatural=peak [0x6616 resolution 24]",
            [
                (["natural": "peak", "name": "a"], .of(9)), (["natural": "peak"], .of(absent: 40)),
                (["natural": "peak", "ele": "5"], .of(1))
            ]
        )
        let told = rules.allLines(forKind: "points").map { line in
            counts.of(line, .point)?["natural=peak"].map { [$0.present.count, $0.absent.count] }
        }
        XCTAssertEqual(told, [[9, 0], [1, 40]])
        XCTAssertNil(counts.of(rules.allLines(forKind: "points")[0], .line))
    }

    func testARuleThatCannotBeJudgedByItsObjectsIsNotCounted() throws {
        for (tail, count, isCounted) in [
            ("resolution 24", GroundCount.of(absent: 3), true), ("resolution 24", .of(absent: 2), false),
            ("resolution 24", .of(1, absent: 1, near: 2), true), ("resolution 24 continue", .of(absent: 9), true),
            ("resolution 20-23", .of(absent: 9), false), ("resolution 20-24", .of(absent: 9), true)
        ] {
            let (rules, counts) = try counts("shop=toys [0x2e00 \(tail)]", [(["shop": "toys"], count)])
            XCTAssertEqual(counts.of(rules.allLines(forKind: "points")[0], .point) != nil, isCounted, tail)
        }
    }

    func testAnObjectCountsForEachRuleThatDrawsIt() throws {
        let (rules, counts) = try counts(
            "natural=* [0x01 resolution 20 continue]\nnatural=peak [0x02 resolution 24]\nnatural=* [0x03 resolution 24]",
            [(["natural": "peak"], .of(5)), (["natural": "rock"], .of(absent: 4))]
        )
        let told = rules.allLines(forKind: "points").map { line in
            [line.number ?? 0]
                + ["natural=peak", "natural=rock"].map { tag in
                    counts.of(line, .point)?[tag].map { $0.present.count + $0.absent.count } ?? 0
                }
        }
        XCTAssertEqual(Set(told), [[1, 5, 4], [2, 5, 0], [3, 0, 4]])
    }

    func testWhatNoRuleDrawsIsCountedApart() throws {
        let (rules, counts) = try counts(
            "shop=toys [0x2e00 resolution 24]",
            [
                (["shop": "toys"], .of(5)), (["natural": "coastline"], .of(1, absent: 6)),
                (["natural": "coastline", "source": "x"], .of(absent: 1))
            ]
        )
        let coast = try XCTUnwrap(counts.withoutRule("natural=coastline", .point))
        XCTAssertEqual([coast.present.count, coast.absent.count], [1, 7])
        XCTAssertNil(counts.withoutRule("shop=toys", .point))
        XCTAssertNil(counts.withoutRule("natural=coastline", .line))
        XCTAssertEqual(counts.of(rules.allLines(forKind: "points")[0], .point)?.keys.sorted(), ["shop=toys"])
        let undrawn = UndrawnRules(rules: counts)
        XCTAssertTrue(undrawn.contains(withoutRule: "natural=coastline", .point))
        XCTAssertFalse(undrawn.contains(withoutRule: "shop=toys", .point))
    }

    /// A pier goes by the rule of a footway.
    func testSquaresAreLeftOutWhereNoMeaningOfTheRuleIsThere() throws {
        let rule = "highway=* [0x16 road_class=0 road_speed=0 resolution 22]"
        for (footway, pier, isLeftOut) in [
            (GroundCount.of(2, absent: 9), GroundCount.of(absent: 90), true),
            (.of(9, absent: 2), .of(absent: 90), false),
            (.of(1, absent: 1), .of(absent: 9), true), (.of(absent: 2), .of(), false)
        ] {
            let folder = try folder(lines: rule + "\n")
            let counts = RuleCounts.of(
                [(["highway": "footway"], .of(500))],
                squares: [(["highway": "footway"], footway), (["highway": "pier"], pier)],
                .line,
                in: folder
            )
            let line = try XCTUnwrap(DefaultRuleBookReader.book(from: folder).allLines(forKind: "lines").first)
            XCTAssertEqual(counts.leavesOutSquares(of: line), isLeftOut, "\(footway) \(pier)")
            XCTAssertNotNil(counts.of(line, .line))
        }
    }

    func testARoadIsJudgedWithoutItsSquaresWhereTheOthersTell() throws {
        let rule = "highway=pedestrian [0x16 road_class=0 road_speed=0 resolution 22]", tags = ["highway": "pedestrian"]
        for (streets, told) in [(GroundCount.of(24, absent: 26), [24, 26]), (.of(1), [6, 200])] {
            let folder = try folder(lines: rule + "\n")
            let counts = RuleCounts.of([(tags, streets)], squares: [(tags, .of(5, absent: 200))], .line, in: folder)
            let line = try XCTUnwrap(DefaultRuleBookReader.book(from: folder).allLines(forKind: "lines").first)
            let count = try XCTUnwrap(counts.of(line, .line)?["highway=pedestrian"])
            XCTAssertEqual([count.present.count, count.absent.count], told)
        }
    }

    func testARuleOfFurtherOutTellsWhatIsMissingCloseUp() throws {
        for (retail, trade, isLeftOut) in [
            (GroundCount.of(28, absent: 62), GroundCount.of(), true), (.of(62, absent: 28), .of(), false),
            (.of(28, absent: 62), .of(5, absent: 1), false), (.of(absent: 2), .of(), false)
        ] {
            let (rules, counts) = try counts(
                "landuse=* [0x12 resolution 20-23]",
                [(["landuse": "retail"], retail), (["landuse": "trade"], trade)]
            )
            let line = try XCTUnwrap(rules.allLines(forKind: "points").first)
            XCTAssertEqual(counts.leavesOutClosest(line, .point), isLeftOut, "\(retail) \(trade)")
        }
    }
}
