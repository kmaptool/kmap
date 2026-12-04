import XCTest

@testable import kmap

final class MilitaryGroundPassTests: RuleTestCase {
    func testClosedGroundIsDrawnFromEighteenAndFacilitiesLater() throws {
        let rules = """
            landuse=military [0x04 resolution 19]
            military=airfield [0x04 resolution 20]
            military=barracks [0x04 resolution 23]
            military=danger_area [0x11 resolution 20]
            military=range [0x04 resolution 20]
            """
        XCTAssertEqual(
            try run(MilitaryGroundPass(), on: rules, in: "polygons"),
            """
            landuse=military [0x04 resolution 18]
            military=airfield [0x04 resolution 20]
            military=barracks [0x04 resolution 23]
            military=danger_area [0x11 resolution 18]
            military=range [0x04 resolution 18]
            """
        )
    }

    func testTheEdgeStartsWithTheFillAndGoesOnToIt() throws {
        let rules = try run(MilitaryGroundPass(), on: "", in: "lines").components(separatedBy: "\n")
            .filter { $0.contains("[0x2d") }
        for zone in ["landuse=military", "military=danger_area", "military=range"] {
            XCTAssertTrue(
                rules.contains { $0.hasPrefix(zone) && $0.hasSuffix("[0x2d resolution 18 continue with_actions]") },
                zone
            )
        }
        for (facility, resolution) in [("airfield", 20), ("base", 20), ("barracks", 23)] {
            XCTAssertTrue(
                rules.contains { $0.hasPrefix("military=\(facility) ") && $0.contains("resolution \(resolution) ") },
                facility
            )
        }
        XCTAssertTrue(
            rules.allSatisfy { $0.contains("continue with_actions]") && $0.contains("set kmap:mil_edge=yes") }
        )
    }
}
