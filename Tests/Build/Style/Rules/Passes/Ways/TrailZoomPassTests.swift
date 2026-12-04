import XCTest

@testable import kmap

final class TrailZoomPassTests: RuleTestCase {
    func testTrailsAreDrawnFromTwentyTwoAndWhatIsNotFoundIsNamed() throws {
        try files.write(
            """
            highway=cycleway [0x11 road_class=0 road_speed=1 resolution 23]
            man_made=cutline [0x23 resolution 21]
            highway=service [0x07 road_class=0 road_speed=1 resolution 23]
            """,
            to: "lines"
        )
        try TrailZoomPass().apply(to: files, log: log)
        XCTAssertEqual(
            try read("lines"),
            """
            highway=cycleway [0x11 road_class=0 road_speed=1 resolution 22]
            man_made=cutline [0x23 resolution 22]
            highway=service [0x07 road_class=0 road_speed=1 resolution 23]
            """
        )
        XCTAssertEqual(warnings.count, 7)
        XCTAssertTrue(log.snapshot().contains { $0.text.hasPrefix("2 trail rule(s)") })
    }

    func testAStyleWithoutLinesIsLeftAlone() throws {
        try TrailZoomPass().apply(to: files, log: log)
        XCTAssertTrue(log.snapshot().isEmpty)
    }
}
