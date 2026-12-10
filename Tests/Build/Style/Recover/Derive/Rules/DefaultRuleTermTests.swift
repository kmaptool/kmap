import XCTest

@testable import kmap

final class DefaultRuleTermTests: XCTestCase {
    func testEachKindOfTermIsJudgedAsMkgmapJudgesIt() {
        let tags = ["highway": "path", "ele": "1200 m"]
        XCTAssertEqual(DefaultRuleTerm("highway=path").holds(for: tags), true)
        XCTAssertEqual(DefaultRuleTerm("highway = 'path'").holds(for: tags), true)
        XCTAssertEqual(DefaultRuleTerm("highway=*").holds(for: tags), true)
        XCTAssertEqual(DefaultRuleTerm("bridge!=*").holds(for: tags), true)
        XCTAssertEqual(DefaultRuleTerm("highway!=track").holds(for: tags), true)
        XCTAssertEqual(DefaultRuleTerm("ele>=1000").holds(for: tags), true)
        XCTAssertEqual(DefaultRuleTerm("ele<1000").holds(for: tags), false)
        XCTAssertEqual(DefaultRuleTerm("width>2").holds(for: tags), false, "a value with no number fails")
    }

    func testATermKmapCannotJudgeSaysSo() {
        XCTAssertNil(DefaultRuleTerm("mkgmap:admin_level2=*").holds(for: [:]))
        XCTAssertNil(DefaultRuleTerm("ele>high").holds(for: ["ele": "3"]))
        XCTAssertNil(DefaultRuleTerm("no operator here").holds(for: [:]))
    }

    func testTheTermsDecideInTheOrderTheyAreWritten() throws {
        let failsFirst = try XCTUnwrap(DefaultRuleLine(file: "lines", text: "highway=track & mkgmap:x=1 [0x0a]"))
        let unknownFirst = try XCTUnwrap(DefaultRuleLine(file: "lines", text: "mkgmap:x=1 & highway=track [0x0a]"))
        let tags = ["highway": "path"]
        XCTAssertEqual(failsFirst.holds(for: tags), false)
        XCTAssertNil(unknownFirst.holds(for: tags))
        XCTAssertNil(try XCTUnwrap(DefaultRuleLine(file: "lines", text: "(a=b | c=d) [0x0a]")).holds(for: tags))
    }

    func testTheCodeIsReadOnce() throws {
        let line = try XCTUnwrap(DefaultRuleLine(file: "points", text: "amenity=fuel [0x2f01 resolution 24]"))
        XCTAssertTrue(line.emits(0x2f01))
        XCTAssertFalse(line.emits(0x2f))
        XCTAssertEqual(line.code, "2f01")
    }
}
