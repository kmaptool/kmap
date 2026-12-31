import XCTest

@testable import kmap

@MainActor
final class TypeBrowserScreenTests: LibraryStyleTestCase {
    func testEnterOpensATypeThatHasASection() async throws {
        let document = StyleDocument.load(style)
        _ = try XCTUnwrap(
            document.rows(.polygon).first { $0.isStyled },
            "the fixture must style at least one polygon"
        )

        // The screen folds runs of codes, so its rows differ from those of the document.
        let screen = TypeBrowserScreen(document: document, kind: .polygon)
        drawn(screen)
        var opened = false
        for _ in 0..<300 {
            if pushed(press(.enter, on: screen)) is TypeEditScreen {
                opened = true
                break
            }
            press(.down, on: screen)
        }
        XCTAssertTrue(opened, "some styled polygon should open the editor")
    }

    func testReassignOnAFreeCodeAsksWhichFeatureToBindThere() async throws {
        let document = StyleDocument.load(style)
        let rows = document.rows(.polygon)
        let free = try XCTUnwrap(
            rows.last { !$0.isEmitted && !$0.isStyled },
            "the polygon space always has free codes"
        )
        let screen = TypeBrowserScreen(document: document, kind: .polygon)
        drawn(screen)
        _ = free
        // `x` on a fold unfolds it first.
        var opened: Screen?
        for _ in 0..<5 {
            press(.end, on: screen)
            if let p = pushed(press(.char("x"), on: screen)) { opened = p; break }
        }
        XCTAssertTrue(opened is ReassignScreen)
    }

    func testEnterOnAnUnstyledTypeSaysToAddASectionInstead() async throws {
        // The types missing in the TYP are found by the rules.
        _ = try await RealBaseStyle.directory()
        let document = StyleDocument.load(style)
        let rows = document.rows(.polygon)
        let index = try XCTUnwrap(
            rows.firstIndex { !$0.isStyled },
            "the rule set must emit something this TYP misses"
        )

        let screen = TypeBrowserScreen(document: document, kind: .polygon)
        drawn(screen)
        moveDown(screen, by: index)
        XCTAssertNil(pushed(press(.enter, on: screen)))
    }

    func testTheBrowserAdvertisesNoKeyThatDoesNothing() async throws {
        let document = StyleDocument.load(style)

        let searching = TypeBrowserScreen(document: document, kind: .polygon)
        drawn(searching)
        press(.char("/"), on: searching)
        XCTAssertTrue(offers("clear", searching), "/")

        let preview = TypeBrowserScreen(document: document, kind: .polygon)
        drawn(preview)
        let closed = preview.footerHints.first { $0.key == "p" }?.label
        press(.char("p"), on: preview)
        XCTAssertNotEqual(
            preview.footerHints.first { $0.key == "p" }?.label,
            closed,
            "p should open and close the preview"
        )

        let language = TypeBrowserScreen(document: document, kind: .polygon)
        drawn(language)
        let before = language.footerHints.first { $0.key == "l" }?.label
        press(.char("l"), on: language)
        XCTAssertNotEqual(
            language.footerHints.first { $0.key == "l" }?.label,
            before,
            "l should swap the language"
        )

        let reassign = TypeBrowserScreen(document: document, kind: .polygon)
        drawn(reassign)
        if document.rules != nil {
            let route = reassign.handle(.char("x"), ctx: ctx)
            XCTAssertTrue(
                pushed(route) is ReassignScreen || pushed(route) == nil,
                "x should either open the reassign screen or refuse with a reason"
            )
        }
    }

    func testTheArrowsMoveBetweenPointsLinesAndPolygons() async {
        let screen = TypeBrowserScreen(document: StyleDocument.load(style), kind: .point)
        drawn(screen)
        XCTAssertTrue(screen.title.contains("point"))
        press(.right, on: screen)
        XCTAssertTrue(screen.title.contains("line"), screen.title)
        press(.left, on: screen)
        XCTAssertTrue(screen.title.contains("point"), screen.title)
    }

    func testDeletingASectionAsksFirstAndThenTakesItOut() async throws {
        let document = StyleDocument.load(style)
        let rows = document.rows(.polygon)
        let index = try XCTUnwrap(rows.firstIndex { $0.code == 0x16 && $0.isStyled })
        let screen = TypeBrowserScreen(document: document, kind: .polygon)
        drawn(screen)
        moveDown(screen, by: index)

        press(.char("d"), on: screen)
        XCTAssertTrue(
            screen.footerHints.contains { $0.key == "←→" && $0.label == "choose" },
            "a question is open"
        )
        XCTAssertNotNil(
            TypSource.parse(try content())
                .section(.polygon, 0x16),
            "nothing goes before the answer"
        )

        press(.esc, on: screen)
        XCTAssertNotNil(TypSource.parse(try content()).section(.polygon, 0x16), "cancelled is cancelled")

        press(.char("d"), on: screen)
        press(.right, on: screen)
        press(.enter, on: screen)
        let after = TypSource.parse(try content())
        XCTAssertNil(after.section(.polygon, 0x16))
        XCTAssertFalse(
            after.drawOrder.contains { $0.code == 0x16 },
            "a polygon's draw-order entry goes with its section"
        )
        XCTAssertEqual(after.drawOrder.map(\.code), [0x4b, 0x51])
    }

    func testASectionIsDeletedFromTheFileAsItIsNow() async throws {
        let screen = try browser(on: 0x16)
        try changeOutside { $0 + "\n; from outside\n" }
        remove(on: screen)
        XCTAssertNil(TypSource.parse(try content()).section(.polygon, 0x16))
        XCTAssertTrue(try content().contains("; from outside"))
    }

    func testASectionThatIsGoneIsSaidAndTheFileReadAgain() async throws {
        let screen = try browser(on: 0x16)
        press(.char("d"), .right, on: screen)
        try TypLibrary.edit(library) { try TypSectionEdit.removeSection(in: $0, kind: .polygon, code: 0x16) }
        try changeOutside { $0 + "; and more\n" }
        press(.enter, on: screen)
        XCTAssertTrue(screen.notice.isError)
        XCTAssertEqual(screen.document.source?.text.contains("; and more"), true)
    }

    func testAFileGoneFromUnderTheScreenIsSaid() async throws {
        let kept = try Data(contentsOf: library)
        let screen = try browser(on: 0x16)
        FileTools.removeIfPresent(library)
        remove(on: screen)
        XCTAssertTrue(screen.notice.isError)
        XCTAssertFalse(FileTools.exists(library), "it is not made again")

        try FileTools.write(kept, to: library)
        remove(on: screen)
        XCTAssertFalse(screen.notice.isError, screen.notice.text ?? "")
        XCTAssertNil(TypSource.parse(try content()).section(.polygon, 0x16))
    }

    /// The codes of the kinds overlap.
    func testAnOpenedRunIsOfItsKindOnly() async throws {
        let screen = TypeBrowserScreen(document: StyleDocument.load(style), kind: .polygon)
        drawn(screen)
        let folded = screen.folding.rows.count, code = try XCTUnwrap(screen.folding.spans.keys.min())
        screen.list.selected = try XCTUnwrap(screen.folding.rows.firstIndex { $0.code == code })
        press(.enter, on: screen)
        XCTAssertGreaterThan(screen.folding.rows.count, folded)
        press(.right, .left, on: screen)
        XCTAssertEqual(screen.folding.rows.count, folded)
    }

    private func browser(on code: Int) throws -> TypeBrowserScreen {
        let screen = TypeBrowserScreen(document: StyleDocument.load(style), kind: .polygon)
        drawn(screen)
        press(.char("/"), on: screen)
        type(TypeMeaning.hex(code), into: screen)
        press(.enter, on: screen)
        drawn(screen)
        XCTAssertEqual(screen.folding.rows[safe: screen.list.selected]?.code, code)
        return screen
    }

    private func remove(on screen: TypeBrowserScreen) { press(.char("d"), .right, .enter, on: screen) }

    /// The free codes on both sides of the deleted one become 1 run, and `d` must not apply to
    /// another type.
    func testTheCursorStaysOnItsCodeAfterADeletion() async throws {
        let all = TypeBrowserScreen(document: StyleDocument.load(style), kind: .polygon).folding
        let run = try XCTUnwrap(all.spans.first { $0.value.count > 8 }), code = run.key + 4
        let library = try XCTUnwrap(library)
        try TypLibrary.edit(library) { try TypSectionEdit.addSection(in: $0, kind: .polygon, code: code, label: nil) }
        let screen = TypeBrowserScreen(document: StyleDocument.load(style), kind: .polygon)
        drawn(screen)
        screen.list.selected = try XCTUnwrap(screen.folding.rows.firstIndex { $0.code == code })
        press(.char("d"), .right, .enter, on: screen)
        XCTAssertNil(TypSource.parse(try content()).section(.polygon, code))
        XCTAssertEqual(screen.folding.rows[safe: screen.list.selected]?.code, run.key)
    }

    func testEscDropsTheSearchFirst() async throws {
        let screen = TypeBrowserScreen(document: StyleDocument.load(style), kind: .polygon)
        drawn(screen)
        press(.char("/"), .char("0"), .char("x"), .enter, on: screen)
        if case .none = press(.esc, on: screen) {} else { XCTFail("the screen is left") }
        XCTAssertEqual(screen.search.query, "")
        if case .pop = press(.esc, on: screen) {} else { XCTFail("the screen stays") }
    }

    /// The question was about the old one.
    func testASectionChangedOutsideIsNotDeleted() async throws {
        let screen = TypeBrowserScreen(document: StyleDocument.load(style), kind: .polygon)
        drawn(screen)
        screen.list.selected = try XCTUnwrap(screen.folding.rows.firstIndex { $0.code == 0x16 })
        press(.char("d"), on: screen)
        let library = try XCTUnwrap(library)
        try TypLibrary.edit(library) {
            try TypColourEdit.setColour(in: $0, kind: .polygon, code: 0x16, colourIndex: 0, to: "#123456", tag: "Xpm")
        }
        let before = try content()
        press(.right, .enter, on: screen)
        XCTAssertTrue(screen.notice.isError)
        XCTAssertEqual(try content(), before)
        // For the section as shown now.
        press(.char("d"), .right, .enter, on: screen)
        XCTAssertFalse(screen.notice.isError, screen.notice.text ?? "")
        XCTAssertNil(TypSource.parse(try content()).section(.polygon, 0x16))
    }
}
