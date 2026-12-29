import XCTest

@testable import kmap

final class XpmReaderTests: XCTestCase {
    /// A note after a header, a palette line or a row may have quotes: a line is read by its quotes
    /// and its width.
    func testNotesWithQuotesAfterAPictureChangeNothingInIt() throws {
        let text = """
            [_point]
            Type=0x2f
            DayXpm="2 1 2 1" ; from "OSM"
            "a c #FF0000" ; "red"
            "b c none"
            "ab" ; "row"
            [end]
            """
        let picture = try XCTUnwrap(TypSource.parse(text).section(.point, 0x2f00)?.dayXpm)
        XCTAssertEqual(picture.charsPerPixel, 1)
        XCTAssertEqual(picture.colours, ["#FF0000", nil])
        XCTAssertEqual(picture.rows, ["ab"])
    }

    /// Only `String` keys have a number.
    func testWidthsAndKeysAreReadAsMkgmapReadsThem() {
        let source = TypSource.parse(
            "[_line]\nType=0x01\nLineWidth=0x3\nBorderWidth=0x1\nType2=0x05\nXpm=\"0 0 2 0\"\n\"1 c #FF0000\"\n\"2 c #00FF00\"\n[end]"
        )
        XCTAssertEqual(source.section(.line, 0x01)?.lineWidth, 3)
        XCTAssertEqual(source.section(.line, 0x01)?.borderWidth, 1)
        XCTAssertNil(source.section(.line, 0x05), "Type2 is no type to mkgmap")
    }

    /// A true-colour picture has a colour for each pixel.
    func testATrueColourRowIsReadWhole() {
        let text = "[_point]\nType=0x2f\nXpm=\"2 1 0 0\"\n\"#FF0000 #00FF00\"\n[end]"
        XCTAssertEqual(TypSource.parse(text).section(.point, 0x2f00)?.xpm?.rows, ["#FF0000 #00FF00"])
    }

    /// `c#RRGGBB`, `# RRGGBB`, tabs, and a blank line before the palette.
    func testPaletteLinesAreReadAsMkgmapScansThem() {
        let text = "[_polygon]\nType=0x01\nXpm=\"0\t0\t2\t1\"\n\n\"a c#FF0000\"\n\"b c # 00FF00\"\n[end]"
        XCTAssertEqual(TypSource.parse(text).section(.polygon, 0x01)?.colours, ["#FF0000", "#00FF00"])
    }

    /// A blank line between the rows is part of the picture.
    func testRowsAfterABlankLineStayInThePicture() throws {
        let bitmap = "[_polygon]\nType=0x01\nXpm=\"2 2 1 1\"\n\"a c #FF0000\"\n\"aa\"\n\n\"aa\"\nString=x\n[end]"
        let source = TypSource.parse(bitmap)
        XCTAssertEqual(source.section(.polygon, 0x01)?.xpm?.rows, ["aa", "aa"])
        let drawn = try XCTUnwrap(source.section(.polygon, 0x01)?.xpm)
        let redrawn = try TypPictureEdit.setPicture(in: source, kind: .polygon, code: 0x01, to: drawn)
        XCTAssertEqual(TypSource.parse(redrawn).section(.polygon, 0x01)?.xpm?.rows, ["aa", "aa"])

        let night = """
            [_point]
            Type=0x2f
            DayXpm="2 2 0 0"
            "#FF0000 #00FF00"

            "#0000FF #FFFFFF"
            NightXpm="2 2 0 0"
            "#110000 #001100"

            "#000011 #111111"
            String=x
            [end]
            """
        let kept = TypThemeEdit.keeping(.night, in: night).text
        XCTAssertEqual(
            TypSource.parse(kept).section(.point, 0x2f00)?.dayXpm?.rows,
            ["#110000 #001100", "#000011 #111111"]
        )
    }

    func testASolidPolygonIsReadAsColoursRatherThanAPicture() throws {
        let source = TypSource.parse(
            """
            [_polygon]
            Type=0x16
            Xpm="0 0 2 0"
            "a c #A0D070"
            "b c #204020"
            String=0x00,Nature reserve
            [end]
            """
        )
        let section = try XCTUnwrap(source.section(.polygon, 0x16))
        let xpm = try XCTUnwrap(section.xpm)
        XCTAssertTrue(xpm.isSolid)
        XCTAssertEqual(xpm.colours, ["#A0D070", "#204020"], "day then night")
        XCTAssertNil(section.picture, "a solid block has no picture to draw")
        XCTAssertEqual(section.englishLabel, "Nature reserve")
    }

    func testATransparentPaletteSlotIsReadAsTransparentRatherThanAsBlack() throws {
        // As a colour, `none` would fill the polygon.
        let source = TypSource.parse(
            """
            [_line]
            Type=0x23
            Xpm="4 1 2 1"
            "! c #789400"
            ". c none"
            "!..!"
            [end]
            """
        )
        let picture = try XCTUnwrap(source.section(.line, 0x23)?.picture)
        XCTAssertEqual(picture.pixels()?.first ?? [], ["#789400", nil, nil, "#789400"])
    }

    /// A semicolon may be a palette key. As a comment it would cut the palette.
    func testASemicolonPaletteKeyIsNotMistakenForAComment() throws {
        let source = TypSource.parse(
            """
            [_point]
            Type=0x2a00
            DayXpm="2 1 2 1"
            "; c #FF0000"
            "a c #00FF00"
            ";a"
            [end]
            """
        )
        let picture = try XCTUnwrap(source.section(.point, 0x2a00)?.picture)
        XCTAssertEqual(picture.palette.count, 2)
        XCTAssertEqual(picture.pixels()?.first ?? [], ["#FF0000", "#00FF00"])
    }

    /// With a short palette or too few rows the pixels have no colours.
    func testEveryPictureAgreesWithItsHeader() {
        let source = TypSource.parse(TypFixture.source)
        for section in source.sections {
            guard let picture = section.picture else { continue }
            XCTAssertEqual(
                picture.palette.count,
                picture.declaredColours,
                "\(section.kind) \(section.hex): palette size"
            )
            XCTAssertEqual(
                picture.rows.count,
                picture.height,
                "\(section.kind) \(section.hex): row count"
            )
            let grid = picture.pixels()
            XCTAssertEqual(grid?.count, picture.height, "\(section.kind) \(section.hex)")
            XCTAssertEqual(grid?.first?.count, picture.width, "\(section.kind) \(section.hex)")
        }
    }

    func testAFullSizeBadgeReadsBackAsATwentySquare() throws {
        let source = TypSource.parse(TypFixture.source)
        let section = try XCTUnwrap(source.section(.point, TypFixture.iconCode))
        XCTAssertEqual(section.englishLabel, "Restaurant")
        XCTAssertEqual(section.russianLabel, "Ресторан")

        let picture = try XCTUnwrap(section.picture)
        XCTAssertEqual(picture.width, TypFixture.iconWidth)
        XCTAssertEqual(picture.height, TypFixture.iconWidth)
        XCTAssertEqual(picture.declaredColours, TypFixture.iconColours)

        let grid = try XCTUnwrap(picture.pixels())
        XCTAssertEqual(grid.count, TypFixture.iconWidth)
        XCTAssertTrue(grid.allSatisfy { $0.count == TypFixture.iconWidth })
        // The badge has a border, so its corner is not clear.
        XCTAssertNotNil(grid[0][0])
        // A semicolon is a key here.
        XCTAssertEqual(picture.palette.count, TypFixture.iconColours)
    }

    /// mkgmap reads 8 digits of a longer number, with the alpha in it.
    func testALongColourIsReadByItsFirst8Digits() {
        let source = TypSource.parse("[_polygon]\nType=0x01\nXpm=\"0 0 1 0\"\n\"a c #00FF00FF00\" alpha=8\n[end]")
        XCTAssertEqual(source.section(.polygon, 0x01)?.colours, ["#00FF0077"])
    }
}
