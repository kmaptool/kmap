import XCTest

@testable import kmap

final class MeaningLeadersTests: XCTestCase {
    func testTheStrongestClaimLeadsEachMeaningAndTag() throws {
        let rules = try MiniRuleBook.load()
        let path = try XCTUnwrap(rules.lines(for: "highway=path", kind: .line))
        let leaders = MeaningLeaders(of: [
            MiniRuleBook.reading(
                .line,
                0x30,
                foreign: true,
                ["p": MiniRuleBook.bucket(path, tag: "highway=path", count: 7)]
            ),
            MiniRuleBook.reading(
                .line,
                0x31,
                foreign: true,
                ["p": MiniRuleBook.bucket(path, tag: "highway=path", count: 3)]
            )
        ])
        XCTAssertEqual(leaders.meaning["p"], 7)
        XCTAssertEqual(leaders.tag["L@highway=path"], 7)
    }

    /// The number is drawn closer up for another thing.
    func testTheClosestZoomIsThatOfTheMeaning() {
        var code = CodeEvidence(kind: .line, type: 0x30)
        code.resolutions = [24: 9, 20: 3]
        var far = MiniRuleBook.bucket([], tag: "highway=trunk", count: 3)
        far.resolutions = [20: 3]
        let reading = CodeReading(key: "L30", code: code, buckets: ["t": far], meant: 12, foreign: true)
        XCTAssertEqual(MeaningLeaders(of: [reading]).finest["t"], 20)
    }

    func testATagIsBuiltOnlyWhereBuildingsAreARealShareOfIt() throws {
        let rules = try MiniRuleBook.load()
        let forest = try XCTUnwrap(rules.lines(for: "landuse=forest", kind: .area))
        let open = MiniRuleBook.bucket(forest, tag: "landuse=forest", count: 100)
        let houses = MiniRuleBook.bucket(forest, tag: "landuse=forest", count: 3, first: 500, built: 3)
        let leaders = MeaningLeaders(of: [
            MiniRuleBook.reading(.area, 0x50, foreign: true, ["open": open]),
            MiniRuleBook.reading(.area, 0x51, foreign: true, ["built": houses])
        ])
        let (built, openTags) = leaders.classedTags()
        XCTAssertTrue(built.isEmpty, "3 mistagged houses do not make the woods built")
        XCTAssertEqual(openTags, ["A@landuse=forest"])
    }
}
