import XCTest

@testable import kmap

/// The last of 2 equal entries is taken.
final class TypSectionReaderTests: XCTestCase {
    func testASectionIsReadEntryByEntry() throws {
        var reader = TypSectionReader(kind: .point, leadingComments: ["; a fuel station"])
        reader.read([
            "Type=0x2f",
            "SubType=0x01",
            "String=0x04,Fuel",
            "DayXpm=\"1 1 1 1\"",
            "\"a c #FF0000\"",
            "\"a\""
        ])
        let section = try XCTUnwrap(reader.section(lines: 0..<8))
        XCTAssertEqual(section.code, 0x2f01)
        XCTAssertEqual(section.comments, ["; a fuel station"])
        XCTAssertEqual(section.labels.first?.text, "Fuel")
        XCTAssertEqual(section.dayXpm?.palette.first?.colour, "#FF0000")
    }

    func testASectionNamingNoTypeIsNone() {
        var reader = TypSectionReader(kind: .line, leadingComments: [])
        reader.read(["LineWidth=2"])
        XCTAssertNil(reader.section(lines: 0..<2))
    }

    /// A label goes to the end of its line, with any `;` in it.
    func testASemicolonInALabelIsPartOfIt() {
        let source = TypSource.parse("[_point]\nType=0x2f\nString=0x00,Camp ; site\n[end]")
        XCTAssertEqual(source.section(.point, 0x2f00)?.labels.first?.text, "Camp ; site")
    }

    /// mkgmap takes the last of `Xpm=` and `DayXpm=` of a point.
    func testTheLaterOfAPointsTwoDayPicturesIsTheOne() {
        let text = """
            [_point]
            Type=0x2f
            DayXpm="1 1 1 1"
            "a c #111111"
            "a"
            Xpm="1 1 1 1"
            "a c #222222"
            "a"
            [end]
            """
        let slots = TypSource.parse(text).section(.point, 0x2f00)?.colourSlots
        XCTAssertEqual(slots?.day.map(\.tag), ["Xpm"])
        XCTAssertEqual(slots?.day.map(\.colour), ["#222222"])
    }

    /// mkgmap skips a symbol before a key: `#LineWidth=4` sets the width.
    func testASymbolBeforeAKeyIsPassedOverAsMkgmapDoes() {
        let source = TypSource.parse("[_line]\nType=0x01\n#LineWidth=4\nXpm=\"0 0 1 0\"\n\"1 c #FF0000\"\n[end]")
        XCTAssertEqual(source.section(.line, 0x01)?.lineWidth, 4)
        XCTAssertNil(TypSyntax.entry(of: "; LineWidth=4"))
    }

    /// mkgmap skips a `DayXpm=` of a line or a polygon.
    func testALineTakesItsPlainPictureOnly() {
        let text = "[_line]\nType=0x01\nDayXpm=\"0 0 1 0\"\n\"1 c #111111\"\nXpm=\"0 0 1 0\"\n\"1 c #222222\"\n[end]"
        XCTAssertEqual(TypSource.parse(text).section(.line, 0x01)?.colours, ["#222222"])
    }
}
