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

    func testAnOddValueIsQuotedForMkgmap() {
        XCTAssertEqual(RuleCondition.quoted("shop=convenience"), "shop=convenience")
        XCTAssertEqual(RuleCondition.quoted("highway=motorway_link"), "highway=motorway_link")
        XCTAssertEqual(RuleCondition.quoted("building=*"), "building=*")
        XCTAssertEqual(RuleCondition.quoted("shop=convenience;alcohol"), #"shop="convenience;alcohol""#)
        XCTAssertEqual(RuleCondition.quoted(#"amenity=bar "x""#), #"amenity='bar "x"'"#)
        XCTAssertEqual(RuleCondition.quoted("shop=магазин"), #"shop="магазин""#)
        XCTAssertNil(RuleCondition.quoted(#"amenity=a'b"c"#))
    }
}
