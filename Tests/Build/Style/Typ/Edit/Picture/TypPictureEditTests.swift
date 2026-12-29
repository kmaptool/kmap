import XCTest

@testable import kmap

final class TypPictureEditTests: XCTestCase {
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

    func testReplacingAPictureLeavesTheRestOfTheSectionAlone() throws {
        let source = TypSource.parse(sample)
        let replacement = XpmBlock(
            width: 2,
            height: 2,
            declaredColours: 2,
            charsPerPixel: 1,
            palette: [
                (key: "x", colour: "#123456"),
                (key: "y", colour: nil)
            ],
            rows: ["xy", "yx"]
        )
        let edited = try TypPictureEdit.setPicture(
            in: source,
            kind: .point,
            code: 0x2a00,
            to: replacement
        )

        // 2 palette lines and 2 rows. The header is the same.
        XCTAssertEqual(changedLines(sample, edited), [16, 17, 18, 19])
        XCTAssertTrue(edited.contains("String=0x00,Restaurant"))
        XCTAssertTrue(edited.contains("Type=0x2a00"))

        let picture = try XCTUnwrap(TypSource.parse(edited).section(.point, 0x2a00)?.picture)
        XCTAssertEqual(picture.pixels() ?? [], [["#123456", nil], [nil, "#123456"]])
    }

    /// Another size has its own header, with its number of rows.
    func testAPictureOfADifferentSizeChangesTheHeaderToMatch() throws {
        let source = TypSource.parse(sample)
        let replacement = XpmBlock(
            width: 3,
            height: 1,
            declaredColours: 1,
            charsPerPixel: 1,
            palette: [(key: "z", colour: "#FFFFFF")],
            rows: ["zzz"]
        )
        let edited = try TypPictureEdit.setPicture(
            in: source,
            kind: .point,
            code: 0x2a00,
            to: replacement
        )
        XCTAssertTrue(edited.contains("DayXpm=\"3 1 1 1\""), edited)

        let picture = try XCTUnwrap(TypSource.parse(edited).section(.point, 0x2a00)?.picture)
        XCTAssertEqual(picture.width, 3)
        XCTAssertEqual(picture.rows, ["zzz"])
    }

    /// With `Xpm=` in place of `DayXpm=` a point would have no icon.
    func testAPointKeepsItsDayXpmTag() throws {
        let source = TypSource.parse(sample)
        let replacement = XpmBlock(
            width: 1,
            height: 1,
            declaredColours: 1,
            charsPerPixel: 1,
            palette: [(key: "z", colour: "#FFFFFF")],
            rows: ["z"]
        )
        let edited = try TypPictureEdit.setPicture(
            in: source,
            kind: .point,
            code: 0x2a00,
            to: replacement
        )
        XCTAssertTrue(edited.contains("DayXpm="), edited)
        XCTAssertFalse(edited.contains("\nXpm=\"1 1"), edited)
    }

    /// A drawing of another type of the file. Its size stays: 2 x 2 on a badge of 20 x 20 is 2 x 2.
    func testADrawingBorrowedFromAnotherTypeArrivesAtItsOwnSize() throws {
        let original = TypFixture.source
        let source = TypSource.parse(original)

        let spring = try XCTUnwrap(source.section(.point, 0x6511)?.picture)
        let restaurant = try XCTUnwrap(source.section(.point, 0x2a00))
        XCTAssertNotEqual(spring.width, restaurant.picture?.width, "the sizes must differ")

        let edited = try TypPictureEdit.setPicture(in: source, kind: .point, code: 0x2a00, to: spring)
        let after = TypSource.parse(edited)

        let replaced = try XCTUnwrap(after.section(.point, 0x2a00))
        XCTAssertEqual(replaced.picture?.width, spring.width)
        XCTAssertEqual(replaced.picture?.height, spring.height)
        XCTAssertEqual(replaced.picture?.pixels(), spring.pixels())

        XCTAssertEqual(replaced.englishLabel, "Restaurant")
        XCTAssertEqual(replaced.russianLabel, "Ресторан")
        XCTAssertEqual(
            replaced.comments,
            restaurant.comments,
            "the provenance comments must survive a drawing being swapped"
        )

        XCTAssertEqual(after.section(.point, 0x6511)?.picture, spring)
        XCTAssertEqual(after.sections.count, source.sections.count)
    }

    func testReplacingAFullSizeIconChangesOnlyItsOwnBlock() throws {
        let original = TypFixture.source
        let source = TypSource.parse(original)
        let restaurant = try XCTUnwrap(source.section(.point, 0x2a00))
        let picture = try XCTUnwrap(restaurant.picture)

        let replacement = XpmBlock(
            width: 2,
            height: 2,
            declaredColours: 1,
            charsPerPixel: 1,
            palette: [(key: "z", colour: "#FFFFFF")],
            rows: ["zz", "zz"]
        )
        let edited = try TypPictureEdit.setPicture(
            in: source,
            kind: .point,
            code: 0x2a00,
            to: replacement
        )

        // Out: a header, 23 palette lines and 20 rows. In: a header, 1 palette line and 2 rows.
        let changed = changedLines(original, edited)
        XCTAssertFalse(changed.isEmpty)
        XCTAssertEqual(picture.declaredColours, TypFixture.iconColours)

        let after = TypSource.parse(edited)
        XCTAssertEqual(
            after.sections.count,
            source.sections.count,
            "no section may be lost or gained"
        )
        XCTAssertEqual(after.section(.point, 0x2a00)?.englishLabel, "Restaurant")
        XCTAssertEqual(after.section(.point, 0x2a00)?.russianLabel, "Ресторан")
        XCTAssertEqual(after.section(.point, 0x2a00)?.picture?.width, 2)

        for kind in MapElementKind.allCases {
            XCTAssertEqual(after.codes(kind), source.codes(kind))
        }
    }

    /// A blank line before the palette is part of the picture.
    func testABlankLineInsideAPictureStaysInsideIt() throws {
        let text = "[_polygon]\nType=0x01\nXpm=\"0 0 1 0\"\n\n\"1 c #FF0000\"\nString=0x00,Red\n[end]"
        let source = TypSource.parse(text)
        let recoloured = try TypColourEdit.setColour(
            in: source,
            kind: .polygon,
            code: 0x01,
            colourIndex: 0,
            to: "#00FF00"
        )
        XCTAssertEqual(TypSource.parse(recoloured).section(.polygon, 0x01)?.colours, ["#00FF00"])
        let drawn = try XCTUnwrap(source.section(.polygon, 0x01)?.xpm)
        let redrawn = try TypPictureEdit.setPicture(in: source, kind: .polygon, code: 0x01, to: drawn)
        XCTAssertFalse(redrawn.contains("\n\n\"1 c"), redrawn)
        XCTAssertEqual(redrawn.components(separatedBy: "#FF0000").count, 2, redrawn)
        XCTAssertTrue(redrawn.contains("String=0x00,Red"))
    }
}
