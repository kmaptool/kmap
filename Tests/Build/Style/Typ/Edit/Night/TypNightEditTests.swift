import XCTest

@testable import kmap

final class TypNightEditTests: XCTestCase {
    private func section(
        _ text: String,
        _ kind: MapElementKind,
        _ code: Int
    ) throws -> TypSection {
        try XCTUnwrap(TypSource.parse(text).section(kind, code))
    }

    func testANightPictureStartsAsACopyOfTheDayOne() throws {
        let source = TypSource.parse(
            """
            [_point]
            Type=0x2a00
            DayXpm="2 2 2 1"
            "a c #FFFFFF"
            "b c none"
            "ab"
            "ba"
            String=0x00,Something
            [end]
            """
        )
        let edited = try TypNightEdit.addNightPicture(in: source, code: 0x2a00)
        let after = try XCTUnwrap(TypSource.parse(edited).section(.point, 0x2a00))

        XCTAssertEqual(after.nightXpm?.rows, after.dayXpm?.rows, "the same drawing")
        XCTAssertEqual(after.nightXpm?.colours, after.dayXpm?.colours, "and its colours, to start")
        XCTAssertEqual(after.englishLabel, "Something")
    }

    /// mkgmap reads the plain `Xpm=` of a point as its day picture, so the night goes after it.
    func testANightPictureFollowsAPlainXpm() throws {
        let source = TypSource.parse(
            """
            [_point]
            Type=0x2a00
            Xpm="2 1 2 1"
            "a c #FFFFFF"
            "b c none"
            "ab"
            [end]
            """
        )
        let edited = try TypNightEdit.addNightPicture(in: source, code: 0x2a00)
        let after = try XCTUnwrap(TypSource.parse(edited).section(.point, 0x2a00))
        XCTAssertEqual(after.nightXpm?.rows, ["ab"])
        XCTAssertEqual(after.xpm?.rows, ["ab"])
    }

    func testAPointThatAlreadyHasOneIsRefused() {
        let source = TypSource.parse(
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
            """
        )
        XCTAssertThrowsError(try TypNightEdit.addNightPicture(in: source, code: 0x2a00))
    }

    func testATwoColourPatternGrowsToFourSoNightCanBeSaid() throws {
        let source = TypSource.parse(
            """
            [_polygon]
            Type=0x0c
            ; a comment that must survive
            Xpm="4 2 2 1"
            "! c #F0D8A8"
            ". c #C8CCC8"
            "!.!."
            ".!.!"
            String=0x19,Промзона
            [end]
            """
        )
        XCTAssertTrue(try section(source.text, .polygon, 0x0c).colourSlots.night.isEmpty)

        let edited = try TypNightEdit.addNightColours(in: source, kind: .polygon, code: 0x0c)
        let after = try section(edited, .polygon, 0x0c)

        // The night pair begins as the day pair.
        XCTAssertEqual(after.colourSlots.day.map(\.colour), ["#F0D8A8", "#C8CCC8"])
        XCTAssertEqual(after.colourSlots.night.map(\.colour), ["#F0D8A8", "#C8CCC8"])

        // The rows have only the first 2 keys.
        XCTAssertEqual(after.picture?.rows, ["!.!.", ".!.!"])
        XCTAssertEqual(
            after.picture?.pixels(),
            source.section(.polygon, 0x0c)?
                .picture?.pixels()
        )
        XCTAssertEqual(after.russianLabel, "Промзона")
        XCTAssertTrue(after.comments.contains { $0.contains("must survive") })
    }

    func testTheNewNightColourIsThenEditableWithoutDisturbingDay() throws {
        let source = TypSource.parse(
            """
            [_line]
            Type=0x07
            Xpm="0 0 2 0"
            "a c #D0D4D0"
            "b c #404040"
            LineWidth=1
            BorderWidth=1
            [end]
            """
        )
        let grown = TypSource.parse(
            try TypNightEdit.addNightColours(
                in: source,
                kind: .line,
                code: 0x07
            )
        )
        let nightFill = try XCTUnwrap(grown.section(.line, 0x07)?.colourSlots.night.first)

        let edited = try TypColourEdit.setColour(
            in: grown,
            kind: .line,
            code: 0x07,
            colourIndex: nightFill.index,
            to: "#101820",
            tag: nightFill.tag
        )
        let after = try section(edited, .line, 0x07)

        XCTAssertEqual(
            after.colourSlots.day.map(\.colour),
            ["#D0D4D0", "#404040"],
            "the day pair must not move"
        )
        XCTAssertEqual(after.colourSlots.night.map(\.colour), ["#101820", "#404040"])
    }

    func testASolidWithOneColourGrowsToTwoSoNightCanBeSaid() throws {
        // As `addSection` writes it: 1 colour and no night.
        let source = TypSource.parse(
            try TypSectionEdit.addSection(
                in: TypSource.parse(""),
                kind: .polygon,
                code: 0x1f,
                colour: "#E3E6C8"
            )
        )
        XCTAssertTrue(try section(source.text, .polygon, 0x1f).colourSlots.night.isEmpty)

        let grown = TypSource.parse(
            try TypNightEdit.addNightColours(
                in: source,
                kind: .polygon,
                code: 0x1f
            )
        )
        let after = try XCTUnwrap(grown.section(.polygon, 0x1f))
        XCTAssertEqual(after.colourSlots.day.map(\.colour), ["#E3E6C8"])
        XCTAssertEqual(after.colourSlots.night.map(\.colour), ["#E3E6C8"])
        XCTAssertEqual(after.xpm?.palette.map(\.key), ["a", "2"])

        let night = try XCTUnwrap(after.colourSlots.night.first)
        let edited = try section(
            try TypColourEdit.setColour(
                in: grown,
                kind: .polygon,
                code: 0x1f,
                colourIndex: night.index,
                to: "#40402E",
                tag: night.tag
            ),
            .polygon,
            0x1f
        )
        XCTAssertEqual(edited.colourSlots.day.map(\.colour), ["#E3E6C8"])
        XCTAssertEqual(edited.colourSlots.night.map(\.colour), ["#40402E"])
    }

    func testASolidLineWithOneColourGrowsTheSameWay() throws {
        let source = TypSource.parse(
            try TypSectionEdit.addSection(
                in: TypSource.parse(""),
                kind: .line,
                code: 0x23
            )
        )
        let after = try section(
            try TypNightEdit.addNightColours(
                in: source,
                kind: .line,
                code: 0x23
            ),
            .line,
            0x23
        )
        XCTAssertEqual(after.colourSlots.day.count, 1)
        XCTAssertEqual(after.colourSlots.night.count, 1)
        XCTAssertEqual(after.lineWidth, 2, "the rest of the section stays")
    }

    func testAPatternNamingOneColourIsRefused() {
        // Not a form of the compiler.
        let source = TypSource.parse(
            """
            [_polygon]
            Type=0x0d
            Xpm="2 2 1 1"
            "! c #F0D8A8"
            "!!"
            "!!"
            [end]
            """
        )
        XCTAssertThrowsError(
            try TypNightEdit.addNightColours(
                in: source,
                kind: .polygon,
                code: 0x0d
            )
        ) { error in
            guard case TypEditError.noNightForm(0x0d) = error else {
                return XCTFail("\(error)")
            }
            XCTAssertTrue(error.localizedDescription.contains("background"))
        }
    }

    func testAnElementThatAlreadySaysSomethingAboutNightIsRefused() {
        let source = TypSource.parse(
            """
            [_polygon]
            Type=0x16
            Xpm="0 0 2 0"
            "a c #A0D070"
            "b c #204020"
            [end]
            """
        )
        // 2 solid colours are already day and night.
        XCTAssertThrowsError(
            try TypNightEdit.addNightColours(
                in: source,
                kind: .polygon,
                code: 0x16
            )
        )
    }

    func testANightIsNotAddedTwice() throws {
        let point = "[_point]\nType=0x2a00\nDayXpm=\"1 1 1 1\"\n\"a c #FFFFFF\"\n\"a\"\n[end]"
        let polygon = "[_polygon]\nType=0x01\nXpm=\"0 0 1 0\"\n\"1 c #FFFFFF\"\n[end]"
        for (text, kind, code) in [(point, MapElementKind.point, 0x2a00), (polygon, .polygon, 0x01)] {
            let once = try TypNightEdit.addNightColours(in: .parse(text), kind: kind, code: code)
            XCTAssertThrowsError(try TypNightEdit.addNightColours(in: .parse(once), kind: kind, code: code)) {
                guard case TypEditError.nightAlreadyThere(code) = $0 else { return XCTFail("\($0)") }
            }
        }
    }
}
