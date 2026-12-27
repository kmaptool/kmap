import XCTest

@testable import kmap

final class CodeReadingTests: XCTestCase {
    func testTheClaimOnARuleIsOfTheObjectsItMayDraw() throws {
        let rules = try MiniRuleBook.load()
        let path = try XCTUnwrap(rules.lines(for: "highway=path", kind: .line)?.first)
        let footway = try XCTUnwrap(rules.lines(for: "highway=footway", kind: .line)?.first)
        let reading = MiniRuleBook.reading(
            .line,
            0x30,
            foreign: true,
            [
                "a": MiniRuleBook.bucket([path], tag: "highway=path", count: 4),
                "b": MiniRuleBook.bucket([path, footway], tag: "highway=footway", count: 3, first: 10)
            ]
        )
        let claim = try XCTUnwrap(reading.claim(on: path))
        XCTAssertEqual(claim.type, 0x30)
        XCTAssertEqual(claim.weight, 7)
        XCTAssertEqual(claim.tags, ["highway=path": 4, "highway=footway": 3])
        XCTAssertEqual(reading.claim(on: footway)?.ids, [10, 11, 12])
    }

    func testTooFewObjectsClaimNothing() throws {
        let path = try XCTUnwrap(try MiniRuleBook.load().lines(for: "highway=path", kind: .line)?.first)
        let few = MiniRuleBook.bucket([path], tag: "highway=path", count: DeriveThresholds.fewestWitnesses - 1)
        XCTAssertNil(MiniRuleBook.reading(.line, 0x30, foreign: true, ["a": few]).claim(on: path))
    }
}
