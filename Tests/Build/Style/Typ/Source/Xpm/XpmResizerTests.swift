import XCTest

@testable import kmap

final class XpmResizerTests: XCTestCase {
    /// The new pixels are clear, not of the first colour of the palette. A clear entry is added
    /// where there is none.
    func testGrowingAPictureFillsTheNewGroundWithNothing() throws {
        let source = TypSource.parse(
            """
            [_point]
            Type=0x2a00
            DayXpm="2 2 1 1"
            "a c #FF0000"
            "aa"
            "aa"
            [end]
            """
        )
        let picture = try XCTUnwrap(source.section(.point, 0x2a00)?.picture)
        let grown = picture.resized(width: 4, height: 3)

        XCTAssertEqual(grown.width, 4)
        XCTAssertEqual(grown.height, 3)
        let grid = try XCTUnwrap(grown.pixels())
        XCTAssertEqual(grid[0], ["#FF0000", "#FF0000", nil, nil])
        XCTAssertEqual(grid[2], [nil, nil, nil, nil], "the new row is clear")
    }

    /// 2 characters a pixel, without a clear colour.
    func testATwoCharacterPictureWithoutAClearColourGrows() throws {
        let picture = XpmBlock(
            width: 1,
            height: 1,
            declaredColours: 1,
            charsPerPixel: 2,
            palette: [(key: "aa", colour: "#FF0000")],
            rows: ["aa"]
        )
        let grown = picture.resized(width: 2, height: 1)
        XCTAssertEqual(grown.width, 2)
        XCTAssertEqual(try XCTUnwrap(grown.pixels())[0], ["#FF0000", nil])
    }

    /// The clear key is as wide as the others.
    func testAThreeCharacterPictureGrowsWithAKeyAsWide() throws {
        let picture = XpmBlock(
            width: 1,
            height: 1,
            declaredColours: 1,
            charsPerPixel: 3,
            palette: [(key: "aaa", colour: "#FF0000")],
            rows: ["aaa"]
        )
        let grown = picture.resized(width: 2, height: 1)
        XCTAssertEqual(grown.palette.last?.key.count, 3)
        XCTAssertEqual(try XCTUnwrap(grown.pixels())[0], ["#FF0000", nil])
    }

    /// From the top left.
    func testShrinkingKeepsTheTopLeft() throws {
        let source = TypSource.parse(
            """
            [_point]
            Type=0x2a00
            DayXpm="3 3 2 1"
            "a c #FF0000"
            "b c #0000FF"
            "aab"
            "aab"
            "bbb"
            [end]
            """
        )
        let picture = try XCTUnwrap(source.section(.point, 0x2a00)?.picture)
        let cropped = picture.resized(width: 2, height: 2)

        XCTAssertEqual(cropped.pixels(), [["#FF0000", "#FF0000"], ["#FF0000", "#FF0000"]])
    }

    func testAResizedPictureSurvivesBeingWrittenOut() throws {
        let source = TypSource.parse(
            """
            [_point]
            Type=0x2a00
            DayXpm="2 2 1 1"
            "a c #FF0000"
            "aa"
            "aa"
            String=0x00,Something
            [end]
            """
        )
        let picture = try XCTUnwrap(source.section(.point, 0x2a00)?.picture)
        let edited = try TypPictureEdit.setPicture(
            in: source,
            kind: .point,
            code: 0x2a00,
            to: picture.resized(width: 5, height: 5)
        )
        let after = try XCTUnwrap(TypSource.parse(edited).section(.point, 0x2a00))

        XCTAssertEqual(after.picture?.width, 5)
        XCTAssertEqual(after.picture?.rows.count, 5)
        XCTAssertEqual(after.picture?.palette.count, after.picture?.declaredColours)
        XCTAssertEqual(after.englishLabel, "Something")
    }

    /// Without a free key there is no clear colour, so the picture does not grow, but can be
    /// cropped.
    func testAFullPaletteCropsButCannotGrow() {
        let keys = XpmKey.alphabet.map(String.init)
        let picture = XpmBlock(
            width: 2,
            height: 1,
            declaredColours: keys.count,
            charsPerPixel: 1,
            palette: keys.enumerated().map { (key: $0.element, colour: String(format: "#%06X", $0.offset)) },
            rows: [keys[0] + keys[1]]
        )
        let cropped = picture.resized(width: 1, height: 1)
        XCTAssertEqual(cropped.width, 1)
        XCTAssertEqual(cropped.palette.count, keys.count, "no clear entry added for a crop")
        XCTAssertEqual(picture.resized(width: 3, height: 1).width, 2)
    }
}
