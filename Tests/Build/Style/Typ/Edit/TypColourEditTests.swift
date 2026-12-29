import XCTest

@testable import kmap

final class TypColourEditTests: XCTestCase {
    private let source = TypSource.parse(
        """
        [_polygon]
        Type=0x10
        Xpm="0 0 1 0"
        "1 c #112233"
        [end]

        [_line]
        Type=0x05
        [end]
        """
    )

    private func section(
        _ text: String,
        _ kind: MapElementKind,
        _ code: Int
    ) throws -> TypSection {
        try XCTUnwrap(TypSource.parse(text).section(kind, code))
    }

    /// The lines that differ, and the change in length.
    private func changedLines(_ before: String, _ after: String) -> [Int] {
        let a = before.components(separatedBy: "\n")
        let b = after.components(separatedBy: "\n")
        var out: [Int] = []
        for i in 0..<max(a.count, b.count) where a[safe: i] != b[safe: i] {
            out.append(i)
        }
        return out
    }

    private let sample = """
        ; -*- coding: UTF-8 -*-
        ; A comment above the section that must survive.

        [_polygon]
        Type=0x16
        ; Nature reserve.  Measured out of a reference product, family 9469.
        Xpm="0 0 2 0"
        "a c #A0D070"
        "b c #204020"
        String=0x00,Nature reserve
        String=0x19,Заповедник
        [end]

        [_point]
        Type=0x2a00
        DayXpm="2 2 2 1"
        "! c #F80000"
        ". c none"
        "!."
        ".!"
        String=0x00,Restaurant
        [end]
        """

    func testAColourPastThePaletteIsRefused() {
        XCTAssertThrowsError(
            try TypColourEdit.setColour(
                in: source,
                kind: .polygon,
                code: 0x10,
                colourIndex: 5,
                to: "#FFFFFF"
            )
        )
        XCTAssertThrowsError(
            try TypColourEdit.setColour(
                in: source,
                kind: .polygon,
                code: 0x10,
                colourIndex: 0,
                to: "grass"
            )
        )
    }

    func testANightColourIsWrittenIntoTheNightBlock() throws {
        let text = """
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
        let source = TypSource.parse(text)
        let edited = try TypColourEdit.setColour(
            in: source,
            kind: .point,
            code: 0x2a00,
            colourIndex: 0,
            to: "#101010",
            tag: "NightXpm"
        )
        let after = try XCTUnwrap(TypSource.parse(edited).section(.point, 0x2a00))

        XCTAssertEqual(after.dayXpm?.colours, ["#FFFFFF"], "the day colour must not move")
        XCTAssertEqual(after.nightXpm?.colours, ["#101010"])
    }

    func testChangingAColourTouchesThatLineAndNoOther() throws {
        let source = TypSource.parse(sample)
        let edited = try TypColourEdit.setColour(
            in: source,
            kind: .polygon,
            code: 0x16,
            colourIndex: 0,
            to: "#68B0F8"
        )

        XCTAssertEqual(changedLines(sample, edited), [7], "only the day colour line")
        XCTAssertEqual(edited.components(separatedBy: "\n")[7], "\"a c #68B0F8\"")
    }

    /// Refused at the edit, not at the build.
    func testAClearMkgmapRefusesIsRefusedAtTheEdit() throws {
        let solid = TypSource.parse("[_polygon]\nType=0x16\nXpm=\"0 0 1 0\"\n\"a c #00AA00\"\n[end]")
        XCTAssertThrowsError(
            try TypColourEdit.setColour(in: solid, kind: .polygon, code: 0x16, colourIndex: 0, to: nil)
        )
        let pair = TypSource.parse("[_line]\nType=0x02\nXpm=\"0 0 2 0\"\n\"a c #000000\"\n\"b c none\"\n[end]")
        XCTAssertThrowsError(try TypColourEdit.setColour(in: pair, kind: .line, code: 0x02, colourIndex: 0, to: "none"))
        XCTAssertNoThrow(try TypColourEdit.setColour(in: pair, kind: .line, code: 0x02, colourIndex: 1, to: "#FFFFFF"))
        XCTAssertNil(TypColourRules.refusal(of: [nil, "#1", nil, "#2"]), "each pair's clear goes behind")
        XCTAssertNotNil(TypColourRules.refusal(of: ["#1", "#2", nil]))
        XCTAssertNotNil(TypColourRules.refusal(of: ["#1", "#2", "#3", "#4", "#5"]))
    }

    /// The rows have the keys of the palette, so a key stays.
    func testThePaletteKeyIsKeptSoThePixelsStillFindTheirColour() throws {
        let source = TypSource.parse(sample)
        let edited = try TypColourEdit.setColour(
            in: source,
            kind: .point,
            code: 0x2a00,
            colourIndex: 0,
            to: "#00FF00"
        )
        XCTAssertTrue(edited.contains("\"! c #00FF00\""), edited)

        let reparsed = TypSource.parse(edited)
        let picture = try XCTUnwrap(reparsed.section(.point, 0x2a00)?.picture)
        XCTAssertEqual(picture.pixels()?.first ?? [], ["#00FF00", nil])
    }

    func testTheSecondColourIsTheNightOne() throws {
        let source = TypSource.parse(sample)
        let edited = try TypColourEdit.setColour(
            in: source,
            kind: .polygon,
            code: 0x16,
            colourIndex: 1,
            to: "#101010"
        )
        XCTAssertEqual(changedLines(sample, edited), [8])
        XCTAssertEqual(
            TypSource.parse(edited).section(.polygon, 0x16)?.colours,
            ["#A0D070", "#101010"]
        )
    }

    func testAColourCanBeMadeTransparent() throws {
        let source = TypSource.parse(sample)
        let edited = try TypColourEdit.setColour(
            in: source,
            kind: .point,
            code: 0x2a00,
            colourIndex: 0,
            to: nil
        )
        XCTAssertTrue(edited.contains("\"! c none\""), edited)
    }

    func testAColourIsWrittenBackInTheCaseTheFileUses() throws {
        let source = TypSource.parse(sample)
        let edited = try TypColourEdit.setColour(
            in: source,
            kind: .polygon,
            code: 0x16,
            colourIndex: 0,
            to: "68b0f8"
        )
        XCTAssertTrue(edited.contains("\"a c #68B0F8\""), edited)
    }

    func testIndentationIsPreserved() throws {
        let indented = "[_polygon]\n    Type=0x16\n    Xpm=\"0 0 1 0\"\n    \"a c #A0D070\"\n[end]"
        let edited = try TypColourEdit.setColour(
            in: TypSource.parse(indented),
            kind: .polygon,
            code: 0x16,
            colourIndex: 0,
            to: "#000000"
        )
        XCTAssertTrue(edited.contains("    \"a c #000000\""), edited)
    }

    func testRubbishIsRefusedAndTheFileIsNotTouched() {
        let source = TypSource.parse(sample)
        XCTAssertThrowsError(
            try TypColourEdit.setColour(
                in: source,
                kind: .polygon,
                code: 0x16,
                colourIndex: 0,
                to: "reddish"
            )
        )
    }

    func testAColourThatIsNotThereIsRefused() {
        let source = TypSource.parse(sample)
        XCTAssertThrowsError(
            try TypColourEdit.setColour(
                in: source,
                kind: .polygon,
                code: 0x16,
                colourIndex: 9,
                to: "#000000"
            )
        )
    }

    func testASectionThatIsNotThereIsRefused() {
        let source = TypSource.parse(sample)
        XCTAssertThrowsError(
            try TypColourEdit.setColour(
                in: source,
                kind: .polygon,
                code: 0x99,
                colourIndex: 0,
                to: "#000000"
            )
        )
        // Line 0x16 and polygon 0x16 are different types.
        XCTAssertThrowsError(
            try TypColourEdit.setColour(
                in: source,
                kind: .line,
                code: 0x16,
                colourIndex: 0,
                to: "#000000"
            )
        )
    }

    /// The other lines stay the same.
    func testOneColourChangedInAWholeFileLeavesEveryOtherLineIdentical() throws {
        let original = TypFixture.source
        let source = TypSource.parse(original)

        let before = try XCTUnwrap(source.section(.polygon, 0x16))
        let edited = try TypColourEdit.setColour(
            in: source,
            kind: .polygon,
            code: 0x16,
            colourIndex: 0,
            to: "#123456"
        )

        let changed = changedLines(original, edited)
        XCTAssertEqual(changed.count, 1, "changed lines: \(changed)")
        XCTAssertTrue(
            before.lines.contains(changed[0]),
            "the changed line must be inside the section that was edited"
        )

        let after = TypSource.parse(edited)
        XCTAssertEqual(after.section(.polygon, 0x16)?.colours.first, "#123456")
        XCTAssertEqual(after.sections.count, source.sections.count)
        XCTAssertEqual(
            after.section(.polygon, 0x16)?.comments,
            before.comments,
            "the provenance comments must be untouched"
        )
    }

    func testAPointsDayEditLandsOnItsDayWhereTheNightComesFirst() throws {
        let text = """
            [_point]
            Type=0x2f
            NightXpm="1 1 1 1"
            "n c #000000"
            "n"
            Xpm="1 1 1 1"
            "d c #FFFFFF"
            "d"
            [end]
            """
        let source = TypSource.parse(text)
        let day = try XCTUnwrap(source.section(.point, 0x2f00)?.picture)
        let red = XpmBlock(
            width: day.width,
            height: day.height,
            declaredColours: 1,
            charsPerPixel: day.charsPerPixel,
            palette: [(key: "d", colour: "#FF0000")],
            rows: day.rows
        )
        let after = try TypPictureEdit.setPicture(in: source, kind: .point, code: 0x2f00, to: red)
        let lines = after.components(separatedBy: "\n")
        XCTAssertEqual(Array(lines[2...4]), ["NightXpm=\"1 1 1 1\"", "\"n c #000000\"", "\"n\""], "the night stays")
        XCTAssertTrue(lines[6].contains("#FF0000"), after)
    }

    /// `alpha=` after a palette line is read as in mkgmap and stays after an edit.
    func testAlphaAfterAPaletteLineIsKeptThroughAnEdit() throws {
        let text = "[_polygon]\nType=0x01\nXpm=\"0 0 1 0\"\n\"1 c #FF0000\" canalalpha=8\n[end]"
        let source = TypSource.parse(text)
        XCTAssertEqual(source.section(.polygon, 0x01)?.colours, ["#FF000077"])
        let edited = try TypColourEdit.setColour(in: source, kind: .polygon, code: 0x01, colourIndex: 0, to: "#00FF00")
        XCTAssertEqual(TypSource.parse(edited).section(.polygon, 0x01)?.colours, ["#00FF0077"])
        let drawn = try XCTUnwrap(source.section(.polygon, 0x01)?.xpm)
        XCTAssertEqual(TypPictureLines.rendered(drawn, tag: "Xpm")[1], "\"1 c #FF000077\"")
    }

    /// A new colour has the alpha of the old one.
    func testANewColourKeepsTheOldAlpha() {
        XCTAssertEqual(TypColourEdit.keepingAlpha("#00FF00", typed: "00ff00", of: "#FF000077"), "#00FF0077")
        XCTAssertEqual(TypColourEdit.keepingAlpha("#00FF00", typed: "#00FF00", of: "#FF0000"), "#00FF00")
        XCTAssertEqual(TypColourEdit.keepingAlpha("#00FF0011", typed: "#00FF0011", of: "#FF000077"), "#00FF0011")
        XCTAssertEqual(
            TypColourEdit.keepingAlpha("#00FF00", typed: "#00FF00FF", of: "#FF000077"),
            "#00FF00",
            "an alpha typed whole makes it whole"
        )
        XCTAssertNil(TypColourEdit.keepingAlpha("none", typed: "none", of: "#FF000077"))
    }

    /// A palette line that is not readable counts as a row, so the index of an edit is by the lines
    /// on the screen.
    func testAnUnreadablePaletteLineDoesNotShiftTheColours() throws {
        let text = "[_polygon]\nType=0x01\nXpm=\"0 0 2 0\"\n\"1 C #FF0000\"\n\"2 c #00FF00\"\n[end]"
        let source = TypSource.parse(text)
        XCTAssertEqual(source.section(.polygon, 0x01)?.colours, ["#00FF00"])
        let edited = try TypColourEdit.setColour(in: source, kind: .polygon, code: 0x01, colourIndex: 0, to: "#0000FF")
        XCTAssertTrue(edited.contains("\"1 C #FF0000\""), edited)
        XCTAssertTrue(edited.contains("\"2 c #0000FF\""), edited)
    }

    /// A colour that is not readable stays in the palette as written.
    func testAColourThatWillNotReadStaysInThePalette() throws {
        let text = "[_polygon]\nType=0x01\nXpm=\"2 1 2 1\"\n\"a c #FF00000\"\n\"b c #00FF00\"\n\"ab\"\n[end]"
        let source = TypSource.parse(text)
        XCTAssertEqual(source.section(.polygon, 0x01)?.colours, ["#FF00000", "#00FF00"])
        XCTAssertEqual(source.section(.polygon, 0x01)?.xpm?.rows, ["ab"])
        let drawn = try XCTUnwrap(source.section(.polygon, 0x01)?.xpm)
        XCTAssertTrue(
            try TypPictureEdit.setPicture(in: source, kind: .polygon, code: 0x01, to: drawn).contains("#FF00000")
        )
    }

    /// A colour that is not readable stays as written with its alpha, and a new one does not get
    /// that alpha.
    func testABrokenColourIsKeptAndLendsNoAlpha() throws {
        let text = "[_polygon]\nType=0x01\nXpm=\"0 0 2 0\"\n\"a c #FF00000\" alpha=8\n\"b c #00FF00OO\"\n[end]"
        let source = TypSource.parse(text)
        XCTAssertEqual(source.section(.polygon, 0x01)?.colours, ["#FF00000", "#00FF00OO"])
        let edited = try TypColourEdit.setColour(in: source, kind: .polygon, code: 0x01, colourIndex: 1, to: "#112233")
        XCTAssertTrue(edited.contains("\"b c #112233\""), edited)
    }
}
