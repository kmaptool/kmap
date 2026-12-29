import XCTest

@testable import kmap

final class DrawOrderEditTests: XCTestCase {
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

    private let ordered = """
        [_drawOrder]
        ; --- 1: ground cover
        Type=0x16,1
        Type=0x050,1
        ; --- 2: built-up
        Type=0x01,2
        ; added by kmap
        Type=0x4d,3
        [end]

        [_polygon]
        Type=0x4d
        Xpm="0 0 1 0"
        "a c #FF00FF"
        [end]
        """

    func testAPolygonMissingFromAnEmptyTableIsAdded() throws {
        let table = TypSource.parse("[_drawOrder]\n[end]\n")
        let text = try DrawOrderEdit.setLevel(in: table, code: 0x1f, to: 4)
        XCTAssertTrue(text.contains("Type=0x1f,4"))
    }

    func testAFileWithoutATableCannotBeOrdered() {
        XCTAssertThrowsError(try DrawOrderEdit.setLevel(in: source, code: 0x10, to: 2))
        XCTAssertThrowsError(
            try DrawOrderEdit.setLevel(
                in: TypSource.parse("[_drawOrder]\n[end]\n"),
                code: 0x10,
                to: 0
            ),
            "levels start at 1"
        )
    }

    func testAPolygonMovesIntoTheGroupOfItsNewLevelAndItsNoteTravels() throws {
        let edited = try DrawOrderEdit.setLevel(
            in: TypSource.parse(ordered),
            code: 0x4d,
            to: 1
        )
        XCTAssertEqual(
            TypSource.parse(edited).drawOrder.map { "\($0.code):\($0.level)" },
            ["22:1", "80:1", "77:1", "1:2"]
        )
        XCTAssertEqual(
            edited,
            """
            [_drawOrder]
            ; --- 1: ground cover
            Type=0x16,1
            Type=0x050,1
            ; added by kmap
            Type=0x4d,1
            ; --- 2: built-up
            Type=0x01,2
            [end]

            [_polygon]
            Type=0x4d
            Xpm="0 0 1 0"
            "a c #FF00FF"
            [end]
            """,
            "the dividers stay where they were; the entry joins its level"
        )
    }

    /// A new level is a new group after the last lower one.
    func testAPolygonCanBeMovedAboveEveryLevelThereIs() throws {
        let edited = try DrawOrderEdit.setLevel(
            in: TypSource.parse(ordered),
            code: 0x16,
            to: 5
        )
        let order = TypSource.parse(edited).drawOrder
        XCTAssertEqual(order.last.map { "\($0.code):\($0.level)" }, "22:5")
        XCTAssertEqual(order.map(\.level), [1, 2, 3, 5], "the rest keep their places")
    }

    /// A note after the level is removed, as the compiler reads it as part of the level.
    func testTheSpellingIsKeptAndATrailingCommentIsDropped() throws {
        let source = TypSource.parse(
            "[_drawOrder]\nType=0x01f,9; added by kmap\n"
                + "Type=0x016,1\n[end]\n"
        )
        let edited = try DrawOrderEdit.setLevel(in: source, code: 0x1f, to: 4)
        XCTAssertEqual(edited, "[_drawOrder]\nType=0x016,1\nType=0x01f,4\n[end]\n")
    }

    /// A missing polygon is put in.
    func testAPolygonMissingFromTheDrawOrderIsPutInAtTheLevelAsked() throws {
        let source = TypSource.parse(ordered)
        let edited = try DrawOrderEdit.setLevel(in: source, code: 0x51, to: 2)
        let order = TypSource.parse(edited).drawOrder
        XCTAssertEqual(
            order.map { "\($0.code):\($0.level)" },
            ["22:1", "80:1", "1:2", "81:2", "77:3"]
        )
        XCTAssertTrue(edited.contains("Type=0x51,2"))
    }

    func testALevelBelowOneAndAFileWithNoTableAreRefused() {
        XCTAssertThrowsError(
            try DrawOrderEdit.setLevel(
                in: TypSource.parse(ordered),
                code: 0x4d,
                to: 0
            )
        )
        XCTAssertThrowsError(
            try DrawOrderEdit.setLevel(
                in: TypSource.parse(sample),
                code: 0x16,
                to: 1
            )
        )
    }

    /// mkgmap reads a header with a note after it, and a draw order without `[end]` before the next
    /// header.
    func testADrawOrderClosedByTheNextHeaderTakesItsEntryInside() throws {
        let text = """
            [_drawOrder]
            Type=0x01,1
            [_polygon] ; the city
            Type=0x01
            Xpm="0 0 1 0"
            "1 c #FF0000"
            [end]
            """
        let source = TypSource.parse(text)
        XCTAssertNotNil(source.section(.polygon, 0x01), "the header with its comment is read")
        var lines = source.lines
        DrawOrderEdit.insert(0x02, into: &lines, level: 2)
        let after = TypSource.parse(lines.joined(separator: "\n"))
        XCTAssertEqual(after.drawOrder.map(\.code), [0x01, 0x02])
        XCTAssertNotNil(after.section(.polygon, 0x01))
        XCTAssertEqual(after.section(.polygon, 0x01)?.lines.count, source.section(.polygon, 0x01)?.lines.count)
    }
}
