import XCTest

@testable import kmap

final class RuleExpressionTests: XCTestCase {
    private let tags = ["a": "1", "b": "2"]

    func testAConditionIsJudgedAsAWhole() throws {
        for (condition, holds) in [
            ("a=1 & b=2", true), ("a=1&b=3", false), ("a=3 | b=2", true), ("a=1 | b=2 & c=3", true),
            ("(a=1 | b=2) & c=3", false), ("!(a=1 & b=3)", true), ("!a=1 | c=*", false),
            ("a=1 & (b=3 | (c=* | b=2))", true), ("a='(1' | b=\"2\"", true)
        ] { XCTAssertEqual(try XCTUnwrap(RuleExpression(condition)).holds(for: tags), holds, condition) }
    }

    func testWhatCannotBeJudgedCountsOnlyWhereItDecides() throws {
        for (condition, holds) in [
            ("mkgmap:x=1 & a=1", nil), ("mkgmap:x=1 & a=2", false), ("a=2 & mkgmap:x=1", false),
            ("is_closed()=true | a=1", true), ("is_closed()=true | a=2", nil), ("!(mkgmap:x=1)", nil)
        ] as [(String, Bool?)] {
            XCTAssertEqual(try XCTUnwrap(RuleExpression(condition)).holds(for: tags), holds, condition)
        }
    }

    func testABrokenConditionIsNone() {
        for text in ["", "a=1 &", "(a=1", "a=1)", "| a=1", "()"] { XCTAssertNil(RuleExpression(text), text) }
    }

    func testAnObjectIsAskedForTheNarrowestTags() throws {
        for (condition, asked) in [
            ("a=1", ["a=1"]), ("a=1 & b=*", ["a=1"]), ("b=* & (a=1 | a=2)", ["a=1", "a=2"]),
            ("a=1 | b=*", ["a=1", "b="]),
            ("a!=1", nil), ("a=1 | b!=*", nil), ("!(a=1)", nil), ("a!=1 & b ~ 'x'", ["b="]), ("a>1", ["a="]),
            ("is_closed()=true", nil), ("kmap:x=1 & a=*", ["a="]), ("kmap:x=1", ["kmap:x=1"])
        ] as [(String, [String]?)] {
            let expression = try XCTUnwrap(RuleExpression(condition))
            XCTAssertEqual(expression.asked?.map { "\($0.key)=\($0.value ?? "")" }, asked, condition)
        }
    }

    func testAllKeysAreToldWithWhetherTheirValueCounts() throws {
        let keys = try XCTUnwrap(RuleExpression("a=1 & !(b=* | c!=2) & d ~ 'x' & e<3 & f!=*")).keys
        XCTAssertEqual(keys.map(\.key), ["a", "b", "c", "d", "e", "f"])
        XCTAssertEqual(keys.map(\.isCompared), [true, false, true, true, true, false])
    }
}
