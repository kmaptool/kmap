import XCTest

@testable import kmap

final class FerrataPassesTests: RuleTestCase {
    private let road =
        "{add foot=yes; add access=no; set vehicle=no; set bicycle=no; set motor_vehicle=no; set mkgmap:unpaved=1}"

    func testEachGradeIsARoadThenALineAheadOfTheStockRuleAndAtItsZoom() throws {
        let stock = "highway=via_ferrata [0x37 resolution 21]  # kmap: a note\nhighway=path [0x0e resolution 22]\n"
        let lines = try run(FerrataGradePass(), on: stock, in: "lines").components(separatedBy: "\n")
        XCTAssertEqual(
            lines[1],
            "highway=via_ferrata & via_ferrata_scale ~ '2[+-]?' & kmap:own_twin!=yes \(road)"
                + " [0x0e road_class=0 road_speed=0 resolution 21 continue]"
        )
        XCTAssertEqual(lines[2], "highway=via_ferrata & via_ferrata_scale ~ '2[+-]?' [0x39 resolution 21]")
        XCTAssertEqual(lines[10], "highway=via_ferrata & via_ferrata_scale ~ '6[+-]?' [0x3d resolution 21]")
        XCTAssertEqual(
            lines[11],
            "highway=via_ferrata & kmap:own_twin!=yes \(road) [0x0e road_class=0 road_speed=0 resolution 21 continue]"
        )
        XCTAssertEqual(lines[12], "highway=via_ferrata [0x37 resolution 21]  # kmap: a note")
    }

    func testAStyleWithoutAViaFerrataIsLeftAlone() throws {
        XCTAssertEqual(try run(FerrataGradePass(), on: "a=b [0x01]", in: "lines"), "a=b [0x01]")
        XCTAssertTrue(log.snapshot().isEmpty)
    }

    func testTheEndIconComesFirstAndGoesOn() throws {
        let rules = try run(FerrataEndPass(), on: "a=b [0x01]", in: "points")
        XCTAssertTrue(rules.hasSuffix("\nkmap:ferrata_end=yes [0x660a resolution 22 continue]\n\na=b [0x01]"))
    }
}
