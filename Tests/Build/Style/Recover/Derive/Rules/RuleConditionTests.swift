import XCTest

@testable import kmap

final class RuleConditionTests: XCTestCase {
    func testLeadingPairsComeFromAlternativesOnly() {
        XCTAssertEqual(
            RuleCondition.leadingPairs(of: "landuse=forest | landuse=wood & foo=bar"),
            ["landuse=forest", "landuse=wood"]
        )
        // Narrowing terms after & and negations are no meanings. A bare `key=*` is a family rule
        // and indexed as one.
        XCTAssertEqual(
            RuleCondition.leadingPairs(of: "highway=* & bicycle=yes"),
            ["highway=*"]
        )
        XCTAssertEqual(RuleCondition.leadingPairs(of: "highway=primar* & foo=bar"), [])
        XCTAssertEqual(RuleCondition.leadingPairs(of: "mkgmap:repair=yes"), [])
    }

    func testAGroupThatNarrowsNamesNothing() {
        for (condition, pairs) in [
            ("building=* & building!=no & (highway=* | historic=*)", ["building=*"]),
            ("junction=roundabout & (highway=primary | highway=primary_link)", []),
            (
                "(highway=primary | highway=primary_link) & (oneway=yes | shop=car)",
                ["highway=primary", "highway=primary_link"]
            ),
            (
                "((shop=car & a=b) | shop=boat) | (shop=art | shop=gift)",
                ["shop=car", "shop=boat", "shop=art", "shop=gift"]
            )
        ] { XCTAssertEqual(RuleCondition.leadingPairs(of: condition), pairs, condition) }
    }

    func testAnOddValueIsQuotedForMkgmap() {
        XCTAssertEqual(RuleCondition.quoted("shop=convenience"), "shop=convenience")
        XCTAssertEqual(RuleCondition.quoted("highway=motorway_link"), "highway=motorway_link")
        XCTAssertEqual(RuleCondition.quoted("building=*"), "building=*")
        XCTAssertEqual(RuleCondition.quoted("shop=convenience;alcohol"), #"shop="convenience;alcohol""#)
        XCTAssertEqual(RuleCondition.quoted(#"amenity=bar "x""#), #"amenity='bar "x"'"#)
        XCTAssertEqual(RuleCondition.quoted("shop=магазин"), #"shop="магазин""#)
        XCTAssertNil(RuleCondition.quoted(#"amenity=a'b"c"#))
    }

    func testATagThatIsNotThere() {
        XCTAssertEqual(RuleCondition.without("a=b"), "a!=b")
        XCTAssertEqual(RuleCondition.without("a=b=c d"), "a!=\"b=c d\"")
        XCTAssertNil(RuleCondition.without("a=\"'"))
    }

    func testAKeyIsWritableByItsLetters() {
        for (key, isWritable) in [
            ("name", true), ("name:ru", true), ("is_in", true), ("a-b.c2", true), ("a b", false), ("a=b", false),
            ("(a", false), ("", false), ("a\"", false)
        ] { XCTAssertEqual(RuleCondition.isWritable(key: key), isWritable, key) }
    }
}
