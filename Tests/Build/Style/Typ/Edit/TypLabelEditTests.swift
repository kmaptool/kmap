import XCTest

@testable import kmap

final class TypLabelEditTests: XCTestCase {
    private func section(
        _ text: String,
        _ kind: MapElementKind,
        _ code: Int
    ) throws -> TypSection {
        try XCTUnwrap(TypSource.parse(text).section(kind, code))
    }

    private let labelled = """
        [_line]
        Type=0x20
        ; a comment that must survive every one of these
        Xpm="0 0 1 0"
        "a c #A89028"
        LineWidth=1
        FontStyle=SmallFont
        DayCustomColor=#685820
        [end]
        """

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

    private let unclosed = """
        [_polygon]
        Type=0x01
        Xpm="4 1 1 1"
        "a c #FF0000"
        "aaaa"

        ; --- water ---
        [_polygon]
        Type=0x02
        Xpm="0 0 1 0"
        "a c #0000FF"
        [end]
        """

    func testTheFontSizeIsReplacedInPlace() throws {
        let edited = try TypLabelEdit.setFontStyle(
            in: TypSource.parse(labelled),
            kind: .line,
            code: 0x20,
            to: "LargeFont"
        )
        let after = try XCTUnwrap(TypSource.parse(edited).section(.line, 0x20))
        XCTAssertEqual(after.fontStyle, "LargeFont")
        XCTAssertTrue(after.comments.contains { $0.contains("must survive") })
    }

    /// Without the tag the receiver chooses the size, which may not be the default.
    func testTheFontSizeCanBeTakenOutAltogether() throws {
        let edited = try TypLabelEdit.setFontStyle(
            in: TypSource.parse(labelled),
            kind: .line,
            code: 0x20,
            to: nil
        )
        XCTAssertNil(TypSource.parse(edited).section(.line, 0x20)?.fontStyle)
        XCTAssertFalse(edited.contains("FontStyle"), edited)
    }

    func testAFontSizeIsAddedWhereThereWasNone() throws {
        let plain = "[_line]\nType=0x20\nXpm=\"0 0 1 0\"\n\"a c #A89028\"\n[end]"
        let edited = try TypLabelEdit.setFontStyle(
            in: TypSource.parse(plain),
            kind: .line,
            code: 0x20,
            to: "NoLabel"
        )
        XCTAssertEqual(TypSource.parse(edited).section(.line, 0x20)?.fontStyle, "NoLabel")
        XCTAssertEqual(TypSource.parse(edited).section(.line, 0x20)?.colours, ["#A89028"])
    }

    /// Without the tag the receiver chooses the colour of the label, not that of the line.
    func testTheLabelColourIsSetAndRemovedOnItsOwn() throws {
        let source = TypSource.parse(labelled)
        XCTAssertEqual(source.section(.line, 0x20)?.dayLabelColour, "#685820")

        let night = try TypLabelEdit.setLabelColour(
            in: source,
            kind: .line,
            code: 0x20,
            night: true,
            to: "#FFD080"
        )
        let withNight = try XCTUnwrap(TypSource.parse(night).section(.line, 0x20))
        XCTAssertEqual(withNight.dayLabelColour, "#685820", "the day one must not move")
        XCTAssertEqual(withNight.nightLabelColour, "#FFD080")
        XCTAssertEqual(withNight.colours, ["#A89028"], "nor the colour the line is drawn in")

        let removed = try TypLabelEdit.setLabelColour(
            in: TypSource.parse(night),
            kind: .line,
            code: 0x20,
            night: false,
            to: nil
        )
        XCTAssertNil(TypSource.parse(removed).section(.line, 0x20)?.dayLabelColour)
        XCTAssertEqual(
            TypSource.parse(removed).section(.line, 0x20)?.nightLabelColour,
            "#FFD080"
        )
    }

    /// The compiler refuses a tag without a colour.
    func testALabelColourThatIsNotAColourIsRefused() {
        let source = TypSource.parse(labelled)
        XCTAssertThrowsError(
            try TypLabelEdit.setLabelColour(
                in: source,
                kind: .line,
                code: 0x20,
                night: false,
                to: "reddish"
            )
        )
        XCTAssertThrowsError(
            try TypLabelEdit.setLabelColour(
                in: source,
                kind: .line,
                code: 0x20,
                night: false,
                to: "none"
            )
        )
    }

    func testALabelIsReplacedInPlace() throws {
        let source = TypSource.parse(sample)
        let edited = try TypLabelEdit.setLabel(
            in: source,
            kind: .polygon,
            code: 0x16,
            language: 0x19,
            to: "Природный заповедник"
        )
        XCTAssertEqual(changedLines(sample, edited), [10])
        XCTAssertEqual(
            TypSource.parse(edited).section(.polygon, 0x16)?.russianLabel,
            "Природный заповедник"
        )
    }

    /// After the last label, so a comment under the labels stays under them.
    func testANewLabelIsAddedBesideTheExistingOnes() throws {
        let source = TypSource.parse(sample)
        let edited = try TypLabelEdit.setLabel(
            in: source,
            kind: .point,
            code: 0x2a00,
            language: 0x19,
            to: "Ресторан"
        )
        let lines = edited.components(separatedBy: "\n")
        let english = try XCTUnwrap(lines.firstIndex(of: "String=0x00,Restaurant"))
        XCTAssertEqual(lines[english + 1], "String=0x19,Ресторан")
        XCTAssertEqual(
            TypSource.parse(edited).section(.point, 0x2a00)?.englishLabel,
            "Restaurant",
            "the existing label must survive"
        )
    }

    func testATagAddedToASectionWithNoEndGoesAfterItsLastPictureRow() throws {
        let after = try TypLabelEdit.setFontStyle(
            in: TypSource.parse(unclosed),
            kind: .polygon,
            code: 0x01,
            to: "SmallFont"
        )
        let lines = after.components(separatedBy: "\n")
        XCTAssertEqual(
            Array(lines[0...5]),
            ["[_polygon]", "Type=0x01", "Xpm=\"4 1 1 1\"", "\"a c #FF0000\"", "\"aaaa\"", "FontStyle=SmallFont"]
        )
        XCTAssertEqual(TypSource.parse(after).section(.polygon, 0x01)?.picture?.rows, ["aaaa"])
    }

    func testALabelAddedToASectionWithNoEndGoesAfterItsLastLine() throws {
        let after = try TypLabelEdit.setLabel(
            in: TypSource.parse(unclosed),
            kind: .polygon,
            code: 0x01,
            language: 4,
            to: "Lake"
        )
        XCTAssertEqual(after.components(separatedBy: "\n")[5], "String=0x04,Lake")
        XCTAssertEqual(TypSource.parse(after).section(.polygon, 0x01)?.picture?.rows, ["aaaa"])
    }

    /// A language in decimal is the same language.
    func testALabelInADecimalLanguageIsEditedInPlace() throws {
        let text = "[_polygon]\nType=0x01\nXpm=\"0 0 1 0\"\n\"1 c #FF0000\"\nString=4,Foo\n[end]"
        let edited = try TypLabelEdit.setLabel(
            in: TypSource.parse(text),
            kind: .polygon,
            code: 0x01,
            language: 4,
            to: "Bar"
        )
        XCTAssertTrue(edited.contains("Bar"))
        XCTAssertFalse(edited.contains("Foo"), edited)
    }

    /// A label without a language has language 0.
    func testALabelWithNoLanguageIsLanguageZeroAndIsEditedInPlace() throws {
        let text = "[_polygon]\nType=0x01\nXpm=\"0 0 1 0\"\n\"1 c #FF0000\"\nString=Car park, paid\n[end]"
        let source = TypSource.parse(text)
        XCTAssertEqual(source.section(.polygon, 0x01)?.labels.first?.language, 0)
        XCTAssertEqual(source.section(.polygon, 0x01)?.labels.first?.text, "Car park, paid")
        let edited = try TypLabelEdit.setLabel(in: source, kind: .polygon, code: 0x01, language: 0, to: "Parking")
        XCTAssertEqual(TypSource.parse(edited).section(.polygon, 0x01)?.labels.map(\.text), ["Parking"])
    }

    /// Spaces around `=` are allowed.
    func testATagWithSpacesAroundItsEqualsIsReplaced() throws {
        let text =
            "[_polygon]\nType=0x01\nXpm=\"0 0 1 0\"\n\"1 c #FF0000\"\nFontStyle = SmallFont\nString = 0x04,Foo\n[end]"
        var edited = try TypLabelEdit.setFontStyle(
            in: TypSource.parse(text),
            kind: .polygon,
            code: 0x01,
            to: "LargeFont"
        )
        edited = try TypLabelEdit.setLabel(
            in: TypSource.parse(edited),
            kind: .polygon,
            code: 0x01,
            language: 4,
            to: "Bar"
        )
        XCTAssertEqual(edited.components(separatedBy: "FontStyle").count, 2, edited)
        XCTAssertTrue(edited.contains("FontStyle=LargeFont"), edited)
        XCTAssertFalse(edited.contains("Foo"), edited)
    }

    /// As TYPViewer writes, and as mkgmap reads.
    func testAColonSeparatedTagIsReadAndReplaced() throws {
        let text = "[_polygon]\nType=0x01\nXpm=\"0 0 1 0\"\n\"1 c #FF0000\"\nDaycustomColor:#4D80B3\n[end]"
        let source = TypSource.parse(text)
        XCTAssertEqual(source.section(.polygon, 0x01)?.dayLabelColour, "#4D80B3")
        let edited = try TypLabelEdit.setLabelColour(
            in: source,
            kind: .polygon,
            code: 0x01,
            night: false,
            to: "#112233"
        )
        XCTAssertEqual(edited.lowercased().components(separatedBy: "daycustomcolor").count, 2, edited)
        XCTAssertEqual(TypSource.parse(edited).section(.polygon, 0x01)?.dayLabelColour, "#112233")
    }

    /// mkgmap reads the last of 2 equal tags. An edit changes that one, and a removal takes both.
    func testATagSetTwiceIsEditedByItsLastLine() throws {
        let text =
            "[_polygon]\nType=0x01\nXpm=\"0 0 1 0\"\n\"1 c #FF0000\"\nFontStyle=SmallFont\nFontStyle=NoLabel\n[end]"
        let set = try TypLabelEdit.setFontStyle(in: TypSource.parse(text), kind: .polygon, code: 0x01, to: "LargeFont")
        XCTAssertEqual(TypSource.parse(set).section(.polygon, 0x01)?.fontStyle, "LargeFont")
        let cleared = try TypLabelEdit.setFontStyle(in: TypSource.parse(text), kind: .polygon, code: 0x01, to: nil)
        XCTAssertFalse(cleared.contains("FontStyle"), cleared)
    }
}
