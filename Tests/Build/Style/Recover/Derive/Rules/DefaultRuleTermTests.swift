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
        XCTAssertNil(DefaultRuleTerm("exit:road_ref=*").holds(for: [:]))
        XCTAssertNil(DefaultRuleTerm("kmap:on=path").holds(for: [:]))
        XCTAssertNil(DefaultRuleTerm("is_closed()=false").holds(for: [:]))
        XCTAssertNil(DefaultRuleTerm("name ~ '('").holds(for: ["name": "("]))
    }

    /// Of the whole value, and with an operator in the pattern.
    func testAPatternIsMatchedAsMkgmapMatchesIt() {
        func holds(_ term: String, _ name: String?) -> Bool? {
            DefaultRuleTerm(term).holds(for: name.map { ["name": $0] } ?? [:])
        }
        XCTAssertEqual(holds("name ~ '.*pipe.*'", "a pipeline"), true)
        XCTAssertEqual(holds("name ~ 'pipe'", "pipeline"), false)
        XCTAssertEqual(holds("name~'a|b'", "bc"), false)
        XCTAssertEqual(holds("name ~ '.*(?=b)b'", "ab"), true)
        XCTAssertEqual(holds(JavaPattern.nameSaying("колод"), "Старый Колодец"), true)
        XCTAssertEqual(holds(JavaPattern.nameSaying("well"), "Maxwell"), false)
        XCTAssertEqual(holds("name ~ '.*'", nil), false)
    }

    /// `shop=* { set name='${shop}' }`: a shop without a name has one.
    func testATagThatARuleSetsMayBeThere() {
        let term = DefaultRuleTerm("name=*")
        XCTAssertEqual(term.holds(for: [:]), false)
        XCTAssertNil(term.holds(for: [:], absent: AbsentTags(made: ["name"])))
        XCTAssertEqual(term.holds(for: ["name": "x"], absent: AbsentTags(made: ["name"])), true)
        XCTAssertEqual(term.holds(for: [:], absent: AbsentTags(made: ["name"], areActionsRun: true)), false)
    }

    func testTheCodeIsReadOnce() throws {
        let line = try XCTUnwrap(DefaultRuleLine(file: "points", text: "amenity=fuel [0x2f01 resolution 24]"))
        XCTAssertTrue(line.emits(0x2f01))
        XCTAssertFalse(line.emits(0x2f))
        XCTAssertEqual(line.code, "2f01")
    }
}
