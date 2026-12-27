import XCTest

@testable import kmap

final class RoadLookTests: XCTestCase {
    private let road = "junction=roundabout [0x02 road_class=3 road_speed=1 resolution 22 continue]"
    private let wide = "junction=roundabout [0x10e04 resolution 22 continue]"
    private let behind = "junction=roundabout [0x10802 resolution 18]"

    private func further(
        _ rules: [String],
        _ rule: String,
        empty: [Int: [Int]] = [:]
    ) throws -> [String] {
        let line = try XCTUnwrap(DefaultRuleLine(file: "lines", text: rule))
        return RoadLook(rules.map { [$0] }).further(line) { ZoomSet(empty[$0] ?? []) }
    }

    func testTheRuleBehindARoadIsTheRoadFurtherOut() throws {
        XCTAssertEqual(try further([road], behind), ["junction=roundabout [0x00002 resolution 18-21]"])
        XCTAssertEqual(
            try further([wide, road], behind),
            [
                "junction=roundabout [0x10e04 resolution 18-21 continue]",
                "junction=roundabout [0x00002 resolution 18-21]"
            ]
        )
    }

    func testNothingIsDrawnWhereTheRoadIsOrWhereTheirMapLacksTheNumber() throws {
        XCTAssertEqual(try further([road], "junction=roundabout [0x10802 resolution 22]"), [])
        XCTAssertEqual(try further([road], behind, empty: [0x02: [18, 19, 20, 21]]), [])
        XCTAssertEqual(
            try further([road], behind, empty: [0x02: [18, 19, 20]]),
            ["junction=roundabout [0x00002 resolution 18-21]"]
        )
        XCTAssertEqual(try further([], behind), [], "a road that is left out")
    }

    func testAStrokeWithABandIsDrawnAtItsOwnZooms() throws {
        let banded = "junction=roundabout [0x10e05 resolution 23-24 continue]"
        XCTAssertEqual(try further([banded, road], behind).filter { $0.contains("0x10e05") }, [])
    }

    func testARuleOverTwoLinesStaysOverTwo() throws {
        let line = try XCTUnwrap(
            DefaultRuleLine(file: "lines", rule: ["junction=roundabout", "    [0x10802 resolution 18]"])
        )
        XCTAssertEqual(
            RoadLook([[road]]).further(line) { _ in ZoomSet() },
            ["junction=roundabout", "    [0x00002 resolution 18-21]"]
        )
    }

    func testTheEntriesOfASheetAreFoundByTheRuleThatTheyReplace() {
        let entries = RoadLook.entries(of: [
            "@@ lines", "- a=b [0x01]", "+ a=b [0x02]", "+ a=b [0x03]", "@@ lines", "# told", "- c=d", "-   [0x04]",
            "+ c=d", "+   [0x05]", "@@ lines", "- e=f [0x06]"
        ])
        XCTAssertEqual(entries, ["a=b [0x01]": [["a=b [0x02]"], ["a=b [0x03]"]], "c=d": [["c=d", "  [0x05]"]]])
    }
}
