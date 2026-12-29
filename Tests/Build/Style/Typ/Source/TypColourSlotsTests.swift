import XCTest

@testable import kmap

final class TypColourSlotsTests: XCTestCase {
    private func section(
        _ text: String,
        _ kind: MapElementKind,
        _ code: Int
    ) throws -> TypSection {
        try XCTUnwrap(TypSource.parse(text).section(kind, code))
    }

    func testTwoSolidColoursAreDayAndNight() throws {
        let slots = try section(
            """
            [_polygon]
            Type=0x16
            Xpm="0 0 2 0"
            "a c #A0D070"
            "b c #204020"
            [end]
            """,
            .polygon,
            0x16
        ).colourSlots

        XCTAssertEqual(slots.day.map(\.colour), ["#A0D070"])
        XCTAssertEqual(slots.night.map(\.colour), ["#204020"])
    }

    /// Day fill, day casing, night fill, night casing.
    func testFourColoursOnACasedLinePairFillWithFillAndCasingWithCasing() throws {
        let slots = try section(
            """
            [_line]
            Type=0x07
            Xpm="0 0 4 0"
            "a c #D0D4D0"
            "b c #404040"
            "c c #B0B4B0"
            "d c #686868"
            LineWidth=1
            BorderWidth=1
            [end]
            """,
            .line,
            0x07
        ).colourSlots

        XCTAssertEqual(slots.day.map(\.role), ["Fill", "Casing"])
        XCTAssertEqual(slots.day.map(\.colour), ["#D0D4D0", "#404040"])
        XCTAssertEqual(slots.night.map(\.colour), ["#B0B4B0", "#686868"])
    }

    /// Day ink, day background, night ink, night background.
    func testAPatternPairsInkWithInkAndBackgroundWithBackground() throws {
        let slots = try section(
            """
            [_line]
            Type=0x23
            Xpm="4 2 4 1"
            "! c #789400"
            ". c none"
            "3 c #445500"
            "4 c none"
            "!..!"
            "..!."
            [end]
            """,
            .line,
            0x23
        ).colourSlots

        XCTAssertEqual(slots.day.map(\.role), ["Ink", "Background"])
        XCTAssertEqual(slots.day.map(\.colour), ["#789400", nil])
        XCTAssertEqual(slots.night.map(\.colour), ["#445500", nil])
    }

    /// 2 colours of a cased line are the day pair. No night is not the same as an equal night.
    func testACasedLineWithOnlyTwoColoursSaysNothingAboutNight() throws {
        let slots = try section(
            """
            [_line]
            Type=0x07
            Xpm="0 0 2 0"
            "a c #D0D4D0"
            "b c #404040"
            LineWidth=1
            BorderWidth=1
            [end]
            """,
            .line,
            0x07
        ).colourSlots

        XCTAssertEqual(slots.day.map(\.colour), ["#D0D4D0", "#404040"])
        XCTAssertEqual(slots.night, [])
    }

    /// The night picture of a point is a block of its own, so a slot has the number of its block.
    func testAPointsNightColoursComeFromItsOwnBlock() throws {
        let slots = try section(
            """
            [_point]
            Type=0x2a00
            DayXpm="1 1 1 1"
            "a c #FFFFFF"
            "a"
            NightXpm="1 1 1 1"
            "a c #202020"
            "a"
            [end]
            """,
            .point,
            0x2a00
        ).colourSlots

        XCTAssertEqual(slots.day.map(\.colour), ["#FFFFFF"])
        XCTAssertEqual(slots.day.map(\.tag), ["DayXpm"])
        XCTAssertEqual(slots.night.map(\.colour), ["#202020"])
        XCTAssertEqual(slots.night.map(\.tag), ["NightXpm"])
    }

    func testAPointWithNoNightBlockSaysNothingAboutNight() throws {
        let slots = try section(
            """
            [_point]
            Type=0x2a00
            DayXpm="1 1 1 1"
            "a c #FFFFFF"
            "a"
            [end]
            """,
            .point,
            0x2a00
        ).colourSlots
        XCTAssertEqual(slots.night, [])
    }

    /// The plain `Xpm=` of a point is its day picture.
    func testAPointWithAPlainXpmHasItsDayColours() {
        let source = TypSource.parse("[_point]\nType=0x2f\nXpm=\"1 1 1 1\"\n\"a c #123456\"\n\"a\"\n[end]")
        let slots = source.section(.point, 0x2f00)?.colourSlots
        XCTAssertEqual(slots?.day.map(\.tag), ["Xpm"])
        XCTAssertEqual(slots?.day.map(\.colour), ["#123456"])
    }
}
