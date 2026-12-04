import XCTest

@testable import kmap

final class ConditionTagsTests: XCTestCase {
    /// A mop-up rule may be the only one with its code.
    func testAMopUpWildcardIsTheMeaningWhenNothingConcreteIsNamed() {
        XCTAssertEqual(ConditionTags.distilled(from: ["man_made=* & area!=no"]), ["man_made=*"])
    }

    /// `name=*` says nothing of what the object is.
    func testAKeyThatOnlyQualifiesTheRuleIsNotAMeaning() {
        XCTAssertEqual(ConditionTags.distilled(from: ["shop=* & name=*"]), ["shop=*"])
        XCTAssertEqual(
            ConditionTags.distilled(from: ["highway=path & oneway=yes"]),
            ["highway=path"]
        )
    }

    func testAWildcardGivesWayToAConcreteValueInTheSameCondition() {
        XCTAssertEqual(ConditionTags.distilled(from: ["leisure=park & name=*"]), ["leisure=park"])
    }

    func testANegationIsNotAMeaning() {
        // `cuisine!=*` says what the rule does not cover.
        XCTAssertEqual(
            ConditionTags.distilled(from: ["amenity=restaurant & cuisine!=*"]),
            ["amenity=restaurant"]
        )
    }

    func testInternalKeysAreNotMeanings() {
        // `kmap:on` is of the rule, not of the object.
        XCTAssertEqual(
            ConditionTags.distilled(from: ["barrier=gate & kmap:on=fence"]),
            ["barrier=gate"]
        )
        XCTAssertEqual(
            ConditionTags.distilled(from: ["highway=motorway & mkgmap:fast_road=yes"]),
            ["highway=motorway"]
        )
    }

    func testTheSameTagReachingACodeTwiceIsListedOnce() {
        XCTAssertEqual(
            ConditionTags.distilled(from: ["shop=car", "shop=car & service=repair"]),
            ["shop=car", "service=repair"]
        )
    }

    func testWhatQualifiesARoadIsNotItsMeaning() {
        for key in ["tunnel", "bridge", "layer", "access", "area", "ref"] {
            XCTAssertEqual(ConditionTags.distilled(from: ["highway=path & \(key)=yes"]), ["highway=path"], key)
            XCTAssertEqual(ConditionTags.plain(of: "highway=path & \(key)=yes"), ["highway=path"], key)
        }
    }

    func testOnlyATagThatStandsAloneIsPlain() {
        for (condition, tags) in [
            ("a=x | b=y", ["a=x", "b=y"]), ("a=x & b=y", []), ("a=x & (b=y | b=z)", []),
            ("a=x & b!=y", ["a=x"]), ("a=x & name=* {set c=z | d=w}", ["a=x"]), ("a ~ 'x.*'", [])
        ] { XCTAssertEqual(ConditionTags.plain(of: condition), tags, condition) }
    }
}
