import XCTest

@testable import kmap

final class TypSyntaxTests: XCTestCase {
    /// A number at the end of a label key is not part of the key.
    func testNumberedLabelKeysAreLabelsWhateverTheNumber() {
        let source = TypSource.parse(
            """
            [_point]
            Type=0x2a00
            String1=0x00,One
            String2=0x04,Two
            String5=0x19,Пять
            String12=0x02,Twelve
            [end]
            """
        )
        let section = source.section(.point, 0x2a00)
        XCTAssertEqual(section?.labels.map(\.text), ["One", "Two", "Пять", "Twelve"])
        XCTAssertEqual(section?.englishLabel, "Two", "0x04 is English, 0x00 is any language")
    }

    func testLabelsKeepTheirLanguageIndex() throws {
        let source = TypSource.parse(
            """
            [_point]
            Type=0x2a00
            String=0x00,Restaurant
            String=0x19,Ресторан
            [end]
            """
        )
        let section = try XCTUnwrap(source.section(.point, 0x2a00))
        XCTAssertEqual(section.englishLabel, "Restaurant")
        XCTAssertEqual(section.russianLabel, "Ресторан")
    }

    func testALabelContainingACommaKeepsIt() throws {
        let source = TypSource.parse(
            """
            [_point]
            Type=0x6511
            String=0x00,Spring, drinking
            [end]
            """
        )
        XCTAssertEqual(source.section(.point, 0x6511)?.englishLabel, "Spring, drinking")
    }

    func testACommentOutsideQuotesIsStillStripped() {
        let source = TypSource.parse("[_id]\nFID=6324 ; the family id\n[end]\n")
        XCTAssertEqual(source.familyID, 6324)
    }

    /// `[end]` may be missing: the next header or the end of the file closes a section.
    func testABlockWithoutItsEndStopsAtTheNextHeader() {
        let source = TypSource.parse(
            """
            [_point]
            Type=0x2f06
            [_point]
            Type=0x2f07
            [end]
            [_line]
            Type=0x05
            """
        )
        XCTAssertEqual(source.sections.map(\.code), [0x2f06, 0x2f07, 0x05])
        XCTAssertEqual(source.sections.map(\.lines), [0..<2, 2..<5, 5..<7])
    }

    /// Spaces in headers, and subtypes of lines and polygons.
    func testHeadersWithSpacesAndSubtypesAreReadAsMkgmapReadsThem() {
        let text =
            "[ _polygon ]\nSubType=0x05\nType=0x01\nXpm=\"0 0 1 0\"\n\"1 c #FF0000\"\n[ end ]\n[_line]\nType=0x10f04\nSubType=0x05\nXpm=\"0 0 1 0\"\n\"1 c #FF0000\"\n[end]"
        let source = TypSource.parse(text)
        XCTAssertNotNil(source.section(.polygon, 0x105))
        XCTAssertNotNil(source.section(.line, 0x10f05))
    }

    /// Other programs leave empty labels.
    func testAnEmptyLabelIsNoName() throws {
        func section(_ labels: String) throws -> TypSection {
            let text = "[_polygon]\nType=0x16\n\(labels)\n[end]"
            return try XCTUnwrap(TypSource.parse(text).section(.polygon, 0x16))
        }
        let filled = try section("String=0x00,Reserve\nString=0x04,\nString=0x19,")
        XCTAssertEqual(filled.englishLanguage, TypLanguage.english, "the one to edit")
        XCTAssertEqual(filled.englishLabel, "Reserve", "the one to show")
        XCTAssertEqual(filled.name(preferringRussian: true), "Reserve")
        let empty = try section("String=0x04,")
        XCTAssertEqual(empty.englishLanguage, TypLanguage.english)
        XCTAssertEqual(empty.englishLabel, "")
        XCTAssertNil(empty.name(preferringRussian: false))
        XCTAssertEqual(try section("LineWidth=1").englishLanguage, TypLanguage.common)
    }
}
