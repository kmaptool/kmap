import XCTest

@testable import kmap

final class ZoomBandFitTests: RuleTestCase {
    func testTheLadderIsEveryResolutionTheBuildDrawsAt() {
        for levels in [LevelsProfile.smooth, .standard] {
            let ladder = ZoomBandFit(levels, pictures: [:]).ladder
            XCTAssertEqual(ladder, ladder.sorted())
            XCTAssertEqual(ladder.last, GarminGrid.fullResolution)
            XCTAssertGreaterThan(ladder.count, 3)
            XCTAssertTrue(ladder.contains(13), "the overview too")
        }
    }

    private func fitted(
        _ text: String,
        _ ladder: [Int],
        pictures: [MapElementKind: Set<Int>] = [:]
    ) throws -> (text: String, fitted: Int) {
        try files.write(text, to: "lines")
        let count = try ZoomBandFit(ladder: ladder, pictures: pictures).apply(to: files)
        return (try read("lines"), count)
    }

    func testABandBetweenTwoResolutionsMovesToTheNearest() throws {
        let ladder = [17, 19, 21, 24]
        let (text, count) = try fitted("a=b [0x01 resolution 20-20]\nc=d [0x02 resolution 22-23]", ladder)
        XCTAssertEqual(text, "a=b [0x01 resolution 19-19]\nc=d [0x02 resolution 21-24]", "the coarser of 2 as near")
        XCTAssertEqual(count, 2)
        let held = "a=b [0x01 resolution 20-22]\nc=d [0x02 resolution 24]"
        XCTAssertEqual(try fitted(held, ladder).text, held)
        XCTAssertEqual(try fitted("a=b [0x01 resolution 20-20]", []).text, "a=b [0x01 resolution 20-20]")
    }

    private func reachingOut(_ rules: [String], pictures: Set<Int> = []) -> [String] {
        ZoomBandFit(ladder: [], pictures: [.line: pictures]).reachingOut(rules, .line)
    }

    func testTheCoarsestStrokeReachesAsFarAsItsRule() {
        let rules = [
            "# highway=trunk [0x100 resolution 1-2] is a comment", "highway=trunk [0x100 resolution 22-24 continue]",
            "highway=trunk [0x101 resolution 18-21 continue]", "highway=trunk {name 'x'} [0x02 resolution 16]",
            "highway=primary [0x03 resolution 12]"
        ]
        var reached = rules
        reached[2] = "highway=trunk [0x101 resolution 16-21 continue]"
        XCTAssertEqual(reachingOut(rules), reached)
        XCTAssertEqual(reachingOut(reached), reached)
        XCTAssertEqual(reachingOut(rules, pictures: [0x01, 0x03, 0x101]), reached)
        XCTAssertEqual(reachingOut(rules, pictures: [0x02]), rules, "the rule is seen there by itself")
    }

    func testAFloorSetApartIsOfTheSameRule() {
        let rules = [
            "natural=scrub [0x5b resolution 18 continue]", "", "natural=scrub [0x100 resolution 21-21 continue]",
            "natural=scrub [0x4f resolution 22]", "", "natural=heath [0x1e resolution 12]"
        ]
        var reached = rules
        reached[2] = "natural=scrub [0x100 resolution 18-21 continue]"
        XCTAssertEqual(reachingOut(rules), reached)
        XCTAssertEqual(reachingOut(rules, pictures: [0x4f]), reached)
        XCTAssertEqual(reachingOut(rules, pictures: [0x5b]), rules)
    }

    func testAStrokeThatOnlyReachesOutIsKept() throws {
        let (text, count) = try fitted("a=b [0x100 resolution 19-21 continue]\na=b [0x02 resolution 17]", [17, 19, 21])
        XCTAssertEqual(text, "a=b [0x100 resolution 17-21 continue]\na=b [0x02 resolution 17]")
        XCTAssertEqual(count, 0)
    }
}
