import XCTest

@testable import kmap

final class TypSourceParserTests: XCTestCase {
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

    /// Byte for byte, as an edit replaces lines by their numbers.
    func testARealisticTypComesBackOutExactlyAsItWentIn() {
        let original = TypFixture.source
        XCTAssertEqual(TypSource.parse(original).text, original)
    }

    func testAFileWithNoTrailingNewlineIsNotGivenOne() {
        let text = "[_id]\nFID=1\n[end]"
        XCTAssertEqual(TypSource.parse(text).text, text)
    }

    func testBlankLinesAndIndentationSurviveParsing() {
        let text = "\n\n[_polygon]\n  Type=0x16\n\n  Xpm=\"0 0 1 0\"\n  \"a c #A0D070\"\n[end]\n\n"
        XCTAssertEqual(TypSource.parse(text).text, text)
    }

    func testTheIdBlockIsRead() {
        let source = TypSource.parse("[_id]\nFID=6324\nProductCode=1\nCodePage=1252\n[end]\n")
        XCTAssertEqual(source.familyID, 6324)
        XCTAssertEqual(source.productID, 1)
        XCTAssertEqual(source.codePage, 1252)
    }

    /// The comments above a section and inside it are part of it.
    func testTheCommentsAboveASectionBelongToIt() throws {
        let source = TypSource.parse(
            """
            ; Restaurant.  Imported from a reference product (family 9469).
            [_point]
            Type=0x2a00
            ; red badge, white knife and fork
            [end]
            """
        )
        let comments = try XCTUnwrap(source.section(.point, 0x2a00)?.comments)
        XCTAssertEqual(comments.count, 2)
        XCTAssertTrue(comments[0].contains("reference product"))
        XCTAssertTrue(comments[1].contains("knife and fork"))
    }

    func testAWholeFileParsesIntoEverySectionItHolds() throws {
        let source = TypSource.parse(TypFixture.source)

        XCTAssertEqual(source.familyID, 6324)
        XCTAssertEqual(source.productID, 1)
        XCTAssertEqual(source.codePage, 1252)

        XCTAssertEqual(source.sections(.point).count, TypFixture.pointCount)
        XCTAssertEqual(source.sections(.line).count, TypFixture.lineCount)
        XCTAssertEqual(source.sections(.polygon).count, TypFixture.polygonCount)

        XCTAssertEqual(
            source.polygonsMissingFromDrawOrder,
            [],
            "a styled polygon absent from [_drawOrder] is never drawn"
        )

        // Language 0x00 is for devices in another language.
        let unlabelled = source.sections.filter { $0.englishLabel == nil }
        XCTAssertEqual(unlabelled.map(\.hex), [], "sections with no English fallback label")
    }

    /// The TYP library of this machine, as the repository has no TYP. Skipped when empty.
    func testEveryTypSourceInTheLibraryParsesAndComesBackUnchanged() throws {
        let sources = TypLibrary.contents().filter { $0.pathExtension.lowercased() == "txt" }
        try XCTSkipIf(sources.isEmpty, "no TYP source in this machine's library")

        for url in sources {
            let original = try XCTUnwrap(TypText.read(url)).text
            let source = TypSource.parse(original)
            XCTAssertEqual(source.text, original, url.lastPathComponent)
            XCTAssertNotNil(source.familyID, url.lastPathComponent)
            // The draw order may be incomplete, as in many imported styles.
            for section in source.sections {
                guard let picture = section.picture else { continue }
                XCTAssertEqual(
                    picture.palette.count,
                    picture.declaredColours,
                    "\(url.lastPathComponent) \(section.hex)"
                )
                XCTAssertEqual(
                    picture.rows.count,
                    picture.height,
                    "\(url.lastPathComponent) \(section.hex)"
                )
            }
        }
    }

    /// `CharacterSet.whitespaces` has no carriage return, so each `[end]` would be missed.
    func testASourceSavedWithWindowsLineEndingsParsesTheSame() {
        let unix = """
            ;kmap
            [_point]
            Type=0x2a00
            String1=0x00,Something
            [end]
            [_polygon]
            Type=0x16
            [end]
            """
        let windows = unix.replacingOccurrences(of: "\n", with: "\r\n")

        let a = TypSource.parse(unix)
        let b = TypSource.parse(windows)
        XCTAssertFalse(a.sections.isEmpty, "the fixture itself has to parse")
        XCTAssertEqual(b.sections.count, a.sections.count)
        XCTAssertEqual(b.codes(.point), a.codes(.point))
        XCTAssertEqual(b.codes(.polygon), a.codes(.polygon))
        XCTAssertEqual(
            b.section(.point, 0x2a00)?.englishLabel,
            a.section(.point, 0x2a00)?.englishLabel
        )
    }

    func testTheHeaderNumbersSurviveWindowsLineEndingsToo() {
        // With the carriage return the family id is not a number.
        let source = TypSource.parse("[_id]\r\nFID=1540\r\nProductCode=25\r\nCodePage=1251\r\n[end]\r\n")
        XCTAssertEqual(source.familyID, 1540)
        XCTAssertEqual(source.productID, 25)
        XCTAssertEqual(source.codePage, 1251)
    }

    /// `Type=0x2f` of a point is 0x2f00, as with `SubType=0x00`.
    func testAPointWithAShortTypeIsItsCodeWithSubtypeNothing() {
        let source = TypSource.parse("[_point]\nType=0x2f\n[end]\n[_point]\nType=0x2a\nSubType=0x01\n[end]")
        XCTAssertEqual(source.sections.map(\.code), [0x2f00, 0x2a01])
    }

    /// The last line is taken.
    func testAPointsSubtypeIsReadInTheOrderTheLinesComeIn() {
        func code(_ body: String) -> [Int] {
            TypSource.parse("[_point]\n\(body)\n[end]").sections.map(\.code)
        }
        XCTAssertEqual(code("SubType=0x05\nType=0x2f"), [0x2f05])
        XCTAssertEqual(code("Type=0x2f05\nSubType=0x01"), [0x2f01])
        XCTAssertEqual(code("Type=0x2f\nSubType=0x03"), [0x2f03])
        XCTAssertEqual(code("Type=0x2f"), [0x2f00])
        XCTAssertEqual(code("Type=0x11605"), [0x11605])
    }

    /// Numbers of a damaged file.
    func testWildNumbersDoNotTrap() {
        let text = """
            [_point]
            Type=0x2f00
            DayXpm="9223372036854775807 1 1 2"
            "ab c #FF0000" alpha=560000000000000000
            "ab"
            [end]
            """
        let source = TypSource.parse(text)
        XCTAssertNotNil(source.section(.point, 0x2f00))
    }

    func testTheCommentAboveTheNextHeaderIsThatSectionsAndOutlivesTheOneBefore() throws {
        let source = TypSource.parse(unclosed)
        XCTAssertEqual(source.section(.polygon, 0x02)?.comments, ["; --- water ---"])
        let after = try TypSectionEdit.removeSection(in: source, kind: .polygon, code: 0x01)
        XCTAssertTrue(after.contains("; --- water ---"), after)
        XCTAssertNotNil(TypSource.parse(after).section(.polygon, 0x02))
    }

    func testACommentsBlockRunsToItsEndWhateverItQuotes() {
        let text = """
            [_comments]
            an old note quoting
            [_polygon]
            Type=0x05
            [end]
            [_polygon]
            Type=0x06
            [end]
            """
        let source = TypSource.parse(text)
        XCTAssertNil(source.section(.polygon, 0x05), "quoted inside the comments, as mkgmap skips it")
        XCTAssertNotNil(source.section(.polygon, 0x06))
    }

    /// In `[_comments]` the line `-[end]` is a comment.
    func testCommentsEndOnlyAtTheirOwnEnd() {
        let source = TypSource.parse("[_comments]\ntext\n-[end]\n[_point]\nType=0x01\n[end]\n[end]")
        XCTAssertNil(source.section(.point, 0x100))
    }

    /// mkgmap skips a symbol before a header: `#[_line]` opens a section.
    func testASymbolBeforeAHeaderOpensTheSection() {
        let source = TypSource.parse("#[_line]\nType=0x02\nXpm=\"0 0 1 0\"\n\"1 c #FF0000\"\n[end]")
        XCTAssertNotNil(source.section(.line, 0x02))
    }
}
