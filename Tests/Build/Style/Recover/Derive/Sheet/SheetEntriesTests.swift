import XCTest

@testable import kmap

final class SheetEntriesTests: XCTestCase {
    private let rows = [
        "@@ lines", "- a=b [0x01 resolution 20]", "+ a=b [0x02 resolution 20 continue]",
        "+ a=b [0x03 resolution 25]", "+ a=b", "+     [0x04 resolution 20]", "@@ points",
        "- a=b [0x01 resolution 20]", "+ a=b [0x05 resolution 20]"
    ]

    private func line(_ file: String, _ text: String = "a=b [0x01 resolution 20]") throws -> DefaultRuleLine {
        try XCTUnwrap(DefaultRuleLine(file: file, text: text))
    }

    func testARuleIsFoundInItsOwnFile() throws {
        var entries = SheetEntries(rows)
        XCTAssertEqual(entries.start(of: try line("lines")), 2)
        XCTAssertEqual(entries.start(of: try line("points")), 8)
        XCTAssertNil(entries.start(of: try line("polygons")))
        XCTAssertEqual(entries.made(for: try line("points")), 8)
        XCTAssertEqual(entries.rows, rows)
        XCTAssertEqual(entries.made(for: try line("polygons")), 11)
        XCTAssertEqual(
            entries.rows.suffix(3),
            ["@@ polygons", "- a=b [0x01 resolution 20]", "+ a=b [0x01 resolution 20]"]
        )
    }

    func testARuleOverTwoLinesStartsAfterBoth() throws {
        let split = try XCTUnwrap(DefaultRuleLine(file: "lines", text: "a=b", continuation: "    [0x01 resolution 20]"))
        let entries = SheetEntries(["@@ lines", "- a=b", "-     [0x01 resolution 20]", "+ a=b", "+     [0x02 level 1]"])
        XCTAssertEqual(entries.start(of: split), 3)
    }

    func testTheNumbersAreThoseThatDraw() throws {
        let entries = SheetEntries(rows)
        XCTAssertEqual(entries.numbers(of: try line("lines")), [0x02, 0x04])
        XCTAssertEqual(entries.numbers(of: try line("polygons")), [0x01], "as it is without an entry")
    }

    func testTheZoomsOfANumberAreThoseOfAllItsRules() throws {
        let rows = [
            "@@ lines", "- a=b [0x01 resolution 20]", "+ a=b [0x02 resolution 16-18 continue]",
            "+ a=b [0x03 resolution 25]", "+ a=b [0x02 resolution 21-22 continue]", "+ a=b",
            "+     [0x04 resolution 20]"
        ]
        let entries = SheetEntries(rows)
        XCTAssertEqual(
            entries.bands(of: try line("lines")),
            [0x02: ZoomBand(low: 16, high: 22), 0x04: ZoomBand(low: 20, high: 24)]
        )
        XCTAssertEqual(entries.bands(of: try line("polygons")), [0x01: ZoomBand(low: 20, high: 24)])
        let split = try XCTUnwrap(DefaultRuleLine(file: "lines", text: "c=d", continuation: "    [0x01 resolution 22]"))
        XCTAssertEqual(entries.bands(of: split), [0x01: ZoomBand(low: 22, high: 24)])
    }

    func testTheNewRulesAreNarrowedButForThoseThatDrawNothing() {
        var entries = SheetEntries(rows)
        entries.narrow(from: 2, by: ["c=d"])
        let narrowed = [
            "+ a=b & c=d [0x02 resolution 20 continue]", "+ a=b [0x03 resolution 25]", "+ a=b & c=d",
            "+     [0x04 resolution 20]"
        ]
        XCTAssertEqual(entries.rows, Array(rows.prefix(2)) + narrowed + Array(rows.suffix(3)))
    }

    func testTheKindsAreLeftOutOfTheNewRules() {
        let own = ["@@ points", "- a=* [0x01 resolution 20]"], hidden = "+ a=* [0x03 resolution 25]"
        var entries = SheetEntries(own + ["+ a=* [0x02 resolution 20 continue]", hidden, "+ a=* [0x05 resolution 20]"])
        entries.narrow(from: 2, without: ["c=d", "e=*"])
        let left = [
            "+ a=* & c!=d & e!=* [0x02 resolution 20 continue]", hidden, "+ a=* & c!=d & e!=* [0x05 resolution 20]"
        ]
        XCTAssertEqual(entries.rows, own + left)
    }

    func testARuleIsPutAtItsPlace() {
        var entries = SheetEntries(rows)
        entries.insert(["x=y", "    [0x06 level 1]"], at: 8)
        XCTAssertEqual(entries.rows, rows.prefix(8) + ["+ x=y", "+     [0x06 level 1]"] + rows.suffix(1))
    }
}
