import XCTest

@testable import kmap

final class ClimbingPassTests: RuleTestCase {
    private let centre =
        "leisure=sports_center | leisure=sports_centre {name '${name} (${sport})' | '${sport}'} [0x2d0a resolution 24]"

    func testAllClimbingHasTheClimberAheadOfTheSportsCentre() throws {
        let rules = try run(ClimbingPass(words: english), on: centre, in: "points").components(separatedBy: "\n")
        XCTAssertEqual(rules.last, centre, "it would draw a gym first")
        XCTAssertEqual(
            rules[1],
            "sport=climbing & leisure=sports_centre & name!=* { name 'Climbing gym' } [0x2c0e resolution 24]"
        )
        for condition in [
            "sport=climbing", "climbing=crag", "(climbing=area | climbing=boulder | climbing=yes)",
            "(climbing=route | climbing=route_bottom)"
        ] {
            XCTAssertTrue(rules.contains("\(condition) { name '${name}' } [0x2c0e resolution 24]"), condition)
            XCTAssertTrue(rules.contains { $0.hasPrefix("\(condition) & name!=* { name '") }, condition)
        }
    }

    func testPlacesFollowTheZoomOfTheRuleAndRoutesDoNot() throws {
        let shifted = centre.replacingOccurrences(of: "24", with: "22")
        let rules = try run(ClimbingPass(words: russian), on: shifted, in: "points").components(separatedBy: "\n")
        XCTAssertTrue(rules.contains("climbing=crag { name '${name}' } [0x2c0e resolution 22]"))
        XCTAssertTrue(
            rules.contains("(climbing=route | climbing=route_bottom) { name '${name}' } [0x2c0e resolution 24]")
        )
    }

    func testItsLabelsAreInTheLanguageOfTheMap() throws {
        XCTAssertFalse(hasCyrillic(try run(ClimbingPass(words: english), on: centre, in: "points")))
        XCTAssertTrue(hasCyrillic(try run(ClimbingPass(words: russian), on: centre, in: "points")))
        XCTAssertFalse(
            StyleAssets.russianLabels.contains("sport=climbing|"),
            "a label for the tag would come before those of the rules"
        )
    }
}
