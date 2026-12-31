import XCTest

@testable import kmap

@MainActor
final class DrawOrderScreenTests: LibraryStyleTestCase {
    func testTheArrowsMoveAPolygonBetweenLevels() async throws {
        let screen = DrawOrderScreen(document: StyleDocument.load(style))
        drawn(screen)
        XCTAssertEqual(screen.rows[safe: 1], .polygon(code: 0x4b, level: 1))

        press(.right, on: screen)
        var order = TypSource.parse(try content()).drawOrder
        XCTAssertEqual(order.first { $0.code == 0x4b }?.level, 2)
        XCTAssertEqual(order.map(\.code), [0x16, 0x51, 0x4b], "it joins its new level after the others there")

        press(.right, on: screen)
        order = TypSource.parse(try content()).drawOrder
        XCTAssertEqual(order.first { $0.code == 0x4b }?.level, 3)

        press(.right, on: screen)
        order = TypSource.parse(try content()).drawOrder
        XCTAssertEqual(order.first { $0.code == 0x4b }?.level, 3)

        press(.left, on: screen)
        press(.left, on: screen)
        press(.left, on: screen)
        order = TypSource.parse(try content()).drawOrder
        XCTAssertEqual(order.first { $0.code == 0x4b }?.level, 1, "and nothing under 1")
    }

    func testAPageUpAtTheTopStaysThere() async throws {
        let screen = DrawOrderScreen(document: StyleDocument.load(style))
        drawn(screen)
        XCTAssertEqual(screen.rows[safe: screen.list.selected], .polygon(code: 0x4b, level: 1))
        press(.pageUp, on: screen)
        XCTAssertEqual(screen.rows[safe: screen.list.selected], .polygon(code: 0x4b, level: 1))
    }

    func testATypedLevelMovesThePolygonStraightThere() async throws {
        let screen = DrawOrderScreen(document: StyleDocument.load(style))
        drawn(screen)
        press(.enter, on: screen)
        XCTAssertTrue(offers("move it there", screen))
        type("2", into: screen)
        press(.enter, on: screen)
        let order = TypSource.parse(try content()).drawOrder
        XCTAssertEqual(order.first { $0.code == 0x4b }?.level, 2)

        press(.enter, on: screen)
        type("9", into: screen)
        press(.enter, on: screen)
        let again = TypSource.parse(try content()).drawOrder
        XCTAssertEqual(again.first { $0.code == 0x4b }?.level, 2, "9 is out of the table")
    }

    func testAForgottenPolygonIsListedFirstAndTheArrowPutsItIn() async throws {
        let source = TypSource.parse(try content())
        try TypLibrary.save(
            try TypSectionEdit.addSection(in: source, kind: .polygon, code: 0x4d),
            to: library
        )
        let text = try content()
            .replacingOccurrences(of: "; added by kmap\nType=0x4d,2\n", with: "")
        try TypLibrary.save(text, to: library)
        XCTAssertEqual(StyleDocument.load(style).polygonsNeverDrawn, [0x4d])

        let screen = DrawOrderScreen(document: StyleDocument.load(style))
        drawn(screen)
        XCTAssertEqual(screen.rows[safe: 1], .polygon(code: 0x4d, level: nil))
        press(.right, on: screen)
        let order = TypSource.parse(try content()).drawOrder
        XCTAssertEqual(order.first { $0.code == 0x4d }?.level, 1)
        XCTAssertEqual(StyleDocument.load(style).polygonsNeverDrawn, [])
    }

    func testAPolygonMovesFromTheLevelItHasInTheFile() async throws {
        let screen = DrawOrderScreen(document: StyleDocument.load(style))
        drawn(screen)
        XCTAssertEqual(screen.rows[safe: 1], .polygon(code: 0x4b, level: 1))
        try TypLibrary.edit(library) { try DrawOrderEdit.setLevel(in: $0, code: 0x4b, to: 3) }
        try changeOutside { $0 + "\n; from outside\n" }
        press(.left, on: screen)
        let text = try content()
        XCTAssertEqual(TypSource.parse(text).drawOrder.first { $0.code == 0x4b }?.level, 2)
        XCTAssertTrue(text.contains("; from outside"))
    }

    func testAStepIsFromTheLevelOfTheRowWhereAPolygonIsListedTwice() async throws {
        try changeOutside { $0.replacingOccurrences(of: "Type=0x51,2\n", with: "Type=0x51,2\nType=0x4b,2\n") }
        let screen = DrawOrderScreen(document: StyleDocument.load(style))
        drawn(screen)
        moveDown(screen, by: 3)
        XCTAssertEqual(screen.rows[safe: screen.list.selected], .polygon(code: 0x4b, level: 2))
        press(.right, on: screen)
        let order = TypSource.parse(try content()).drawOrder
        XCTAssertEqual(order.filter { $0.code == 0x4b }.map(\.level), [3])
    }

    func testARefusedStepLeavesTheCursorWhereItWas() async throws {
        try changeOutside { $0.replacingOccurrences(of: "Type=0x51,2\n", with: "Type=0x51,2\nType=0x4b,3\n") }
        let screen = DrawOrderScreen(document: StyleDocument.load(style))
        drawn(screen)
        moveDown(screen, by: 3)
        press(.right, on: screen)
        XCTAssertTrue(screen.notice.isError)
        XCTAssertEqual(screen.rows[safe: screen.list.selected], .polygon(code: 0x4b, level: 3))
    }

    func testATypedLevelIsCheckedAgainstTheFileAsItIsNow() async throws {
        let screen = DrawOrderScreen(document: StyleDocument.load(style))
        drawn(screen)
        try TypLibrary.edit(library) { try DrawOrderEdit.setLevel(in: $0, code: 0x51, to: 3) }
        for key: KeyEvent in [.enter, .char("4"), .enter] { _ = screen.handle(key, ctx: ctx) }
        XCTAssertFalse(screen.notice.isError, screen.notice.text ?? "")
        try TypLibrary.edit(library) { try DrawOrderEdit.setLevel(in: $0, code: 0x51, to: 1) }
        for key: KeyEvent in [.enter, .char("9"), .enter] { _ = screen.handle(key, ctx: ctx) }
        XCTAssertTrue(screen.notice.isError)
        XCTAssertTrue(screen.rows.contains(.polygon(code: 0x51, level: 1)), "read again after a refusal")
    }

    func testAPolygonFarOverTheOthersGoesDown() async throws {
        try TypLibrary.edit(library) { try DrawOrderEdit.setLevel(in: $0, code: 0x4b, to: 9) }
        let screen = DrawOrderScreen(document: StyleDocument.load(style))
        drawn(screen)
        moveDown(screen, by: screen.rows.filter { $0.code != nil }.count - 1)
        XCTAssertEqual(screen.rows[safe: screen.list.selected], .polygon(code: 0x4b, level: 9))
        press(.right, on: screen)
        XCTAssertTrue(screen.notice.isError)
        press(.left, on: screen)
        XCTAssertEqual(screen.rows[safe: screen.list.selected], .polygon(code: 0x4b, level: 8))
    }

    func testAnEntryWithoutASectionMovesToo() async throws {
        try changeOutside { $0.replacingOccurrences(of: "Type=0x51,2\n", with: "Type=0x51,2\nType=0x4d,2\n") }
        let screen = DrawOrderScreen(document: StyleDocument.load(style))
        drawn(screen)
        moveDown(screen, by: screen.rows.filter { $0.code != nil }.count - 1)
        XCTAssertEqual(screen.rows[safe: screen.list.selected], .polygon(code: 0x4d, level: 2))
        press(.right, on: screen)
        XCTAssertEqual(screen.rows[safe: screen.list.selected], .polygon(code: 0x4d, level: 3))
    }

    func testAPolygonThatTheFileHasNoMoreIsNotListedAgain() async throws {
        let screen = DrawOrderScreen(document: StyleDocument.load(style))
        drawn(screen)
        try TypLibrary.edit(library) { try TypSectionEdit.removeSection(in: $0, kind: .polygon, code: 0x4b) }
        press(.right, on: screen)
        XCTAssertTrue(screen.notice.isError)
        XCTAssertFalse(screen.rows.contains { $0.code == 0x4b })
    }

    func testAFileGoneFromUnderTheScreenIsSaid() async throws {
        let kept = try Data(contentsOf: library)
        let screen = DrawOrderScreen(document: StyleDocument.load(style))
        drawn(screen)
        FileTools.removeIfPresent(library)
        press(.right, on: screen)
        XCTAssertTrue(screen.notice.isError)
        XCTAssertFalse(screen.rows.isEmpty, "the rows of before stay")
        XCTAssertFalse(FileTools.exists(library), "it is not made again")

        try FileTools.write(kept, to: library)
        press(.right, on: screen)
        XCTAssertFalse(screen.notice.isError, screen.notice.text ?? "")
    }
}
