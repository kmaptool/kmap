import XCTest

@testable import kmap

final class NewPatternTests: XCTestCase {
    private func picture(_ kind: String, _ colours: [String], _ lines: String = "") throws -> XpmBlock {
        let palette = zip("abcd", colours).map { "\"\($0) c \($1)\"" }.joined(separator: "\n")
        let text = "[_\(kind)]\nType=0x02\nXpm=\"0 0 \(colours.count) 0\"\n\(palette)\n\(lines)\n[end]\n"
        let section = try XCTUnwrap(TypSource.parse(text).sections.first)
        return try XCTUnwrap(NewPattern.picture(for: section))
    }

    /// The colour of the first pixel of each row.
    private func rows(_ picture: XpmBlock) -> [String?] {
        PixelGrid(picture).rows.map { picture.palette[$0[0]].colour }
    }

    func testACasedLineKeepsItsCasingAndWidth() throws {
        let line = try picture(
            "line",
            ["#FFFFFF", "#000000", "#888888", "#222222"],
            "LineWidth=3\nBorderWidth=1"
        )
        XCTAssertEqual(rows(line), ["#000000", "#FFFFFF", "#FFFFFF", "#FFFFFF", "#000000"])
        XCTAssertEqual(line.palette.map(\.colour), ["#FFFFFF", "#000000", "#888888", "#222222"])
        XCTAssertEqual(line.width, 32)
    }

    /// Without night colours the device makes them from the day.
    func testACasedLineOfTheDayOnlyHasTheSameByNight() throws {
        let line = try picture("line", ["#FFFFFF", "#000000"], "LineWidth=1\nBorderWidth=2")
        XCTAssertEqual(rows(line), ["#000000", "#000000", "#FFFFFF", "#000000", "#000000"])
        XCTAssertEqual(line.palette.map(\.colour), ["#FFFFFF", "#000000", "#FFFFFF", "#000000"])
    }

    func testARoadWithAClearFillKeepsItsRails() throws {
        let line = try picture("line", ["none", "#000000"], "LineWidth=2\nBorderWidth=1")
        XCTAssertEqual(rows(line), ["#000000", nil, nil, "#000000"])
    }

    /// A line pattern has at most 7 rows.
    func testAWideLineLosesFillAndNotCasing() throws {
        let line = try picture("line", ["#FFFFFF", "#000000"], "LineWidth=9\nBorderWidth=1")
        XCTAssertEqual(rows(line).count, 7)
        XCTAssertEqual([rows(line).first, rows(line).last], ["#000000", "#000000"])
        XCTAssertEqual(rows(line).filter { $0 == "#FFFFFF" }.count, 5)
        XCTAssertEqual(rows(try picture("line", ["#FFFFFF", "#000000"], "LineWidth=1\nBorderWidth=9")).count, 7)
    }

    /// 2 colours are the day and the night.
    func testASolidOneIsClearBehindItsInk() throws {
        for (kind, lines, height) in [("line", "LineWidth=4", 4), ("line", "", 1), ("polygon", "", 32)] {
            let pattern = try picture(kind, ["#FFFFFF", "#888888"], lines)
            XCTAssertEqual(pattern.palette.map(\.colour), ["#FFFFFF", nil, "#888888", nil])
            XCTAssertEqual(rows(pattern), Array(repeating: "#FFFFFF", count: height))
        }
    }

    /// A pattern cannot have 2 clear colours.
    func testAHalfWithoutAColourTakesThatOfTheOther() throws {
        let polygon = try picture("polygon", ["none", "#112233"])
        XCTAssertEqual(polygon.palette.map(\.colour), ["#112233", nil, "#112233", nil])
        let widths = "LineWidth=1\nBorderWidth=1"
        let line = try picture("line", ["none", "none", "#112233", "#445566"], widths)
        XCTAssertEqual(line.palette.map(\.colour), ["#112233", "#445566", "#112233", "#445566"])
    }
}
