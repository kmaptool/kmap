import XCTest

@testable import kmap

final class TypSectionEditTests: XCTestCase {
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

    func testAddingWhatIsAlreadyThereIsRefused() {
        XCTAssertThrowsError(try TypSectionEdit.addSection(in: source, kind: .line, code: 0x05))
    }

    func testANewSectionWearsThePlaceholderUntilSomebodyChooses() throws {
        let text = try TypSectionEdit.addSection(in: source, kind: .polygon, code: 0x1f)
        XCTAssertTrue(text.contains(TypSectionEdit.placeholderColour))
    }

    func testRemovingTheLastSectionTakesTheBlankLineAboveIt() throws {
        // After the last section there is no blank line, so the one before it goes.
        let text = try TypSectionEdit.removeSection(in: source, kind: .line, code: 0x05)
        XCTAssertFalse(text.contains("[_line]"))
        XCTAssertFalse(text.hasSuffix("\n\n"))
        XCTAssertTrue(text.contains("Type=0x10"), "the other section is untouched")
    }

    /// The receiver draws a type without a section its own way.
    func testASectionCanBeCreatedForATypeTheFileDoesNotStyle() throws {
        let source = TypSource.parse(sample)
        XCTAssertNil(source.section(.point, 0x2f06))

        let edited = try TypSectionEdit.addSection(
            in: source,
            kind: .point,
            code: 0x2f06,
            label: "amenity=bank"
        )
        let after = TypSource.parse(edited)

        let added = try XCTUnwrap(after.section(.point, 0x2f06))
        XCTAssertEqual(added.englishLabel, "amenity=bank")
        XCTAssertNotNil(added.picture, "a point needs something to draw")
        XCTAssertEqual(
            added.picture?.colours.compactMap { $0 },
            ["#FF00FF"],
            "magenta: a new section is not a finished one"
        )
    }

    func testEverySectionAlreadyThereSurvivesTheAddition() throws {
        let source = TypSource.parse(sample)
        let edited = try TypSectionEdit.addSection(in: source, kind: .line, code: 0x23)
        let after = TypSource.parse(edited)

        XCTAssertEqual(after.sections.count, source.sections.count + 1)
        XCTAssertEqual(after.section(.polygon, 0x16)?.colours, ["#A0D070", "#204020"])
        XCTAssertEqual(after.section(.point, 0x2a00)?.englishLabel, "Restaurant")
        XCTAssertTrue(
            edited.hasPrefix(sample.components(separatedBy: "\n")[0]),
            "the file it was added to comes first and unchanged"
        )
    }

    func testAddingOneThatIsAlreadyThereIsRefused() {
        let source = TypSource.parse(sample)
        XCTAssertThrowsError(try TypSectionEdit.addSection(in: source, kind: .polygon, code: 0x16))
    }

    /// A polygon outside `[_drawOrder]` is not drawn.
    func testANewPolygonIsPutIntoTheDrawOrderAsWellAsGivenASection() throws {
        let withOrder = """
            [_drawOrder]
            Type=0x16,1
            Type=0x51,2
            [end]

            [_polygon]
            Type=0x16
            Xpm="0 0 1 0"
            "a c #A0D070"
            [end]
            """
        let source = TypSource.parse(withOrder)
        let edited = try TypSectionEdit.addSection(in: source, kind: .polygon, code: 0x4d)
        let after = TypSource.parse(edited)

        XCTAssertNotNil(after.section(.polygon, 0x4d))
        XCTAssertTrue(
            after.drawOrder.contains { $0.code == 0x4d },
            "a polygon missing from the draw order is never drawn"
        )
        XCTAssertEqual(after.polygonsMissingFromDrawOrder, [])
        // Above the ground cover.
        XCTAssertEqual(after.drawOrder.first { $0.code == 0x4d }?.level, 2)
    }

    /// The compiler reads an entry to the end of its line, so a note goes above it.
    func testADrawOrderEntryCarriesNothingButTheTypeAndItsLevel() throws {
        let source = TypSource.parse("[_drawOrder]\nType=0x16,1\n[end]\n")
        let edited = try TypSectionEdit.addSection(in: source, kind: .polygon, code: 0x4d)
        let entry = try XCTUnwrap(
            edited.split(separator: "\n").map(String.init)
                .first { $0.hasPrefix("Type=0x4d,") }
        )
        XCTAssertEqual(entry, "Type=0x4d,1")
        XCTAssertFalse(entry.contains(";"), "a comment here is read as part of the level")
    }

    /// Only polygons have a draw order.
    func testALineIsNotPutIntoTheDrawOrder() throws {
        let source = TypSource.parse("[_drawOrder]\nType=0x16,1\n[end]\n")
        let edited = try TypSectionEdit.addSection(in: source, kind: .line, code: 0x0d)
        XCTAssertEqual(TypSource.parse(edited).drawOrder.map(\.code), [0x16])
    }

    func testASectionCanBeRemovedAndItsNeighboursStayWordForWord() throws {
        let source = TypSource.parse(sample)
        let edited = try TypSectionEdit.removeSection(in: source, kind: .polygon, code: 0x16)
        let after = TypSource.parse(edited)

        XCTAssertNil(after.section(.polygon, 0x16))
        XCTAssertEqual(after.sections.count, source.sections.count - 1)
        XCTAssertEqual(after.section(.point, 0x2a00)?.englishLabel, "Restaurant")
        // The blank line under the block goes with it, the comments above stay.
        XCTAssertEqual(
            edited,
            """
            ; -*- coding: UTF-8 -*-
            ; A comment above the section that must survive.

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
        )
    }

    func testRemovingTheLastSectionKeepsTheFileEndingInANewline() throws {
        let source = TypSource.parse(sample + "\n")
        let edited = try TypSectionEdit.removeSection(in: source, kind: .point, code: 0x2a00)
        XCTAssertTrue(edited.hasSuffix("[end]\n"))
        XCTAssertFalse(edited.hasSuffix("\n\n"), "no gap is left hanging at the end")
        XCTAssertEqual(TypSource.parse(edited).sections.map(\.code), [0x16])
    }

    func testRemovingOneThatIsNotThereIsRefused() {
        let source = TypSource.parse(sample)
        XCTAssertThrowsError(try TypSectionEdit.removeSection(in: source, kind: .line, code: 0x16))
    }

    /// The entry of the draw order goes with its section and its note, above it or behind the
    /// level.
    func testRemovingAPolygonTakesItOutOfTheDrawOrderAsWell() throws {
        let withOrder = """
            [_drawOrder]
            Type=0x16,1
            ; added by kmap
            Type=0x4d,2
            Type=0x04d,3; added by kmap
            Type=0x51,2
            [end]

            [_polygon]
            Type=0x4d
            Xpm="0 0 1 0"
            "a c #FF00FF"
            [end]

            [_polygon]
            Type=0x16
            Xpm="0 0 1 0"
            "a c #A0D070"
            [end]
            """
        let source = TypSource.parse(withOrder)
        let edited = try TypSectionEdit.removeSection(in: source, kind: .polygon, code: 0x4d)
        let after = TypSource.parse(edited)

        XCTAssertNil(after.section(.polygon, 0x4d))
        XCTAssertEqual(after.drawOrder.map(\.code), [0x16, 0x51])
        XCTAssertFalse(edited.contains("added by kmap"), "the note went with its entry")
        XCTAssertEqual(
            edited,
            """
            [_drawOrder]
            Type=0x16,1
            Type=0x51,2
            [end]

            [_polygon]
            Type=0x16
            Xpm="0 0 1 0"
            "a c #A0D070"
            [end]
            """,
            "what stayed was not rewritten"
        )
    }

    /// Only polygons have a draw order.
    func testRemovingALineLeavesTheDrawOrderAlone() throws {
        let text =
            "[_drawOrder]\nType=0x16,1\n[end]\n\n[_line]\nType=0x16\n"
            + "Xpm=\"0 0 1 0\"\n\"a c #A0D070\"\n[end]\n"
        let edited = try TypSectionEdit.removeSection(
            in: TypSource.parse(text),
            kind: .line,
            code: 0x16
        )
        XCTAssertEqual(TypSource.parse(edited).drawOrder.map(\.code), [0x16])
        XCTAssertNil(TypSource.parse(edited).section(.line, 0x16))
    }
}
