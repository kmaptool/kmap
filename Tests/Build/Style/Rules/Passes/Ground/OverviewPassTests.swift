import XCTest

@testable import kmap

final class OverviewPassTests: RuleTestCase {
    private func polygons(_ rules: String) throws -> String {
        try run(OverviewPass(words: english), on: rules, in: "polygons")
    }

    func testPlainCoverMovesOneZoomAndTexturesWaitForThePaths() throws {
        for (rule, resolution) in [
            ("natural=scree | natural=shingle [0x54", 19), ("natural=grassland [0x55", 19),
            ("waterway=river [0x1f", 19),
            ("natural=bare_rock | natural=rock & area=yes | natural=stone [0x56", 19),
            ("landuse=forest | landuse=wood [0x50", 22), ("natural=wood [0x50", 22), ("natural=scrub [0x4f", 22)
        ] { XCTAssertEqual(try polygons(rule + " resolution 18]"), rule + " resolution \(resolution)]") }
        XCTAssertTrue(log.snapshot().allSatisfy { $0.text.hasPrefix("1 ground-cover rule(s)") })
    }

    func testWaterReservesAndFloorsStay() throws {
        for rule in [
            "natural=water [0x3c resolution 18]", "leisure=nature_reserve [0x16 resolution 18]",
            "natural=scrub [0x5b resolution 18 continue]"
        ] { XCTAssertEqual(try polygons(rule), rule) }
        XCTAssertTrue(log.snapshot().isEmpty)
    }

    func testTheForestRulesAreFoundInEitherLanguage() throws {
        for words in [english, russian] {
            let written = ForestRules(words: words).lines(resolution: 18).joined(separator: "\n")
            let moved = try run(OverviewPass(words: words), on: written, in: "polygons")
            XCTAssertEqual(moved, ForestRules(words: words).lines(resolution: 22).joined(separator: "\n"))
        }
    }

    func testTheMainRoadsReachTheOverviewAndOthersDoNot() throws {
        let rules = """
            highway=motorway & mkgmap:fast_road=yes [0x01 road_class=4 road_speed=7 resolution 14]
            highway=motorway [0x01 road_class=4 road_speed=7 resolution 15]
            highway=trunk & mkgmap:fast_road=yes [0x02 road_class=4 road_speed=5 resolution 15]
            highway=trunk [0x02 road_class=4 road_speed=5 resolution 18]
            highway=primary & mkgmap:fast_road=yes [0x03 road_class=4 road_speed=4 resolution 17]
            highway=primary [0x03 road_class=3 road_speed=4 resolution 19]
            boundary=national [0x1e resolution 17]
            highway=secondary [0x04 road_class=2 road_speed=3 resolution 20]
            """
        try files.write(rules, to: "lines")
        try OverviewPass(words: english).apply(to: files, log: log)
        let moved = try read("lines").components(separatedBy: "\n").compactMap {
            $0.allMatches("resolution [0-9]+").first
        }
        XCTAssertEqual(moved, [13, 14, 14, 15, 15, 16, 14, 20].map { "resolution \($0)" })
        XCTAssertEqual(log.snapshot().map(\.text), ["7 road rule(s) lowered onto the overview submap"])
    }
}
