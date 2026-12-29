import XCTest

@testable import kmap

final class TypSectionTests: XCTestCase {
    /// A pattern with only clear pixels is blank, though it has a colour. Its text stays the same.
    func testAPatternWithNothingVisibleInItSaysSo() throws {
        let source = TypSource.parse(
            """
            [_id]
            FID=1
            ProductCode=1
            CodePage=1252
            [end]

            [_line]
            Type=0x01
            Xpm="4 2 2 1"
            "! c #809BC0"
            "# c none"
            "####"
            "####"
            [end]

            [_line]
            Type=0x02
            Xpm="4 2 2 1"
            "! c #809BC0"
            "# c none"
            "!!##"
            "!!##"
            [end]
            """
        )

        let blank = try XCTUnwrap(source.section(.line, 0x01))
        XCTAssertNotNil(blank.picture, "the pattern is there; it is its pixels that are not")
        XCTAssertTrue(blank.patternIsBlank)
        XCTAssertEqual(
            blank.colours.first ?? nil,
            "#809BC0",
            "the one colour it names is what a device can draw it in"
        )

        let dashed = try XCTUnwrap(source.section(.line, 0x02))
        XCTAssertFalse(dashed.patternIsBlank)
    }

    func testASectionWithNoPictureAtAllIsNotCalledBlank() {
        // A solid line has no pattern, which is not a blank one.
        let source = TypSource.parse(
            """
            [_id]
            FID=1
            ProductCode=1
            CodePage=1252
            [end]

            [_line]
            Type=0x03
            Xpm="0 0 2 0"
            "! c #FF0000"
            "# c #000000"
            LineWidth=3
            [end]
            """
        )
        XCTAssertEqual(source.section(.line, 0x03)?.patternIsBlank, false)
    }
}
