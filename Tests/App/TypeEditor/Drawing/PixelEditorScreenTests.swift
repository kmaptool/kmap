import XCTest

@testable import kmap

@MainActor
final class PixelEditorScreenTests: LibraryStyleTestCase {
    func testSpacePaintsAndUndoPutsItBack() async throws {
        let screen = try editor(.point, 0x2a00)
        drawn(screen)
        XCTAssertFalse(screen.title.hasSuffix("·"), "nothing changed yet")

        press(.char("]"), on: screen)  // a different colour
        press(.char(" "), on: screen)  // paint with it
        XCTAssertTrue(screen.title.hasSuffix("·"), "space should paint")

        press(.char("u"), on: screen)
        XCTAssertFalse(screen.title.hasSuffix("·"), "u should undo it")
    }

    func testThePixelEditorOffersAPickerWhereAColourIsWanted() async throws {
        let screen = try editor(.point, 0x2a00)
        drawn(screen)
        press(.char("a"), on: screen)
        XCTAssertTrue(screen.footerHints.contains { $0.key == "^P" }, "adding a colour should offer the picker")

        press(.ctrl("p"), on: screen)
        XCTAssertTrue(offers("take it", screen), "^P should open it")

        press(.esc, on: screen)
        XCTAssertFalse(offers("take it", screen), "esc should go back to typing, not out of the prompt")
    }

    func testThePickerIsNotOfferedWhereAColourIsNotWanted() async throws {
        let screen = try editor(.point, 0x2a00)
        drawn(screen)
        press(.char("s"), on: screen)
        XCTAssertFalse(screen.footerHints.contains { $0.key == "^P" })
    }

    func testMovingThePointerMovesTheCursorWithoutPainting() async throws {
        let screen = try editor(.point, 0x2a00)
        drawn(screen)
        let event = MouseEvent(
            action: .move,
            x: 2 + 3 + 5 * 2,
            y: 2 + 1 + 1 + 4,
            isPrimary: false
        )
        press(.mouse(event), on: screen)
        XCTAssertFalse(screen.title.hasSuffix("·"), "hovering must not change the picture")
    }

    func testTabMovesBetweenThePictureAndTheColourList() async throws {
        let screen = try editor(.point, 0x2a00)
        drawn(screen)
        XCTAssertTrue(offers("choose a colour", screen))

        press(.tab, on: screen)
        XCTAssertTrue(
            offers("the colour you paint with", screen),
            "tab should hand the arrows to the colour list"
        )

        press(.down, on: screen)
        press(.tab, on: screen)
        XCTAssertTrue(offers("choose a colour", screen), "tab should hand them back")
    }

    func testTheColourInHandIsWhatSpacePaintsWith() async throws {
        let screen = try editor(.point, 0x2a00)
        drawn(screen)
        // Painting with the same colour changes nothing.
        press(.tab, on: screen)
        press(.down, on: screen)
        press(.tab, on: screen)
        press(.char(" "), on: screen)
        XCTAssertTrue(screen.title.hasSuffix("·"), "the colour in hand should be painted")
    }

    func testTheDrawingScreenAsksForThePointer() async throws {
        let screen = try editor(.point, 0x2a00)
        XCTAssertTrue(screen.wantsMouse)
        // Mouse reporting takes text selection from the terminal.
        XCTAssertFalse(StyleListScreen().wantsMouse)
        XCTAssertFalse(TypeBrowserScreen(document: StyleDocument.load(style)).wantsMouse)
    }

    func testAClickLandsOnThePixelUnderIt() async throws {
        let screen = try editor(.point, 0x2a00)
        drawn(screen)
        press(.char("]"), on: screen)
        // The canvas starts at column 3 and row 1.
        let event = MouseEvent(
            action: .press,
            x: 2 + 3 + 4 * 2,
            y: 2 + 1 + 1 + 3,
            isPrimary: true
        )
        press(.mouse(event), on: screen)
        XCTAssertTrue(screen.title.hasSuffix("·"), "a click on the canvas should paint")
    }

    func testAStrokeStartedOffTheCanvasHasItsOwnUndo() async throws {
        let screen = try editor(.point, 0x2a00)
        drawn(screen)
        press(.char("]"), on: screen)
        let before = screen.picture.shown
        press(.mouse(MouseEvent(action: .press, x: 0, y: 0, isPrimary: true)), on: screen)
        // 1 pixel would be undone even pixel by pixel.
        for column in [4, 5] {
            _ = screen.handle(
                .mouse(MouseEvent(action: .drag, x: 2 + 3 + column * 2, y: 2 + 1 + 1 + 3, isPrimary: true)),
                ctx: ctx
            )
        }
        XCTAssertTrue(screen.title.hasSuffix("·"), "the drag should paint")
        press(.char("u"), on: screen)
        XCTAssertFalse(screen.title.hasSuffix("·"), "u should take the whole stroke back")
        XCTAssertEqual(screen.picture.shown, before)
    }

    /// A pattern taller than the terminal leaves room for them.
    func testThePromptAndThePaletteAreOnAnOrdinaryTerminal() async throws {
        let screen = try editor(.polygon, 0x16)
        press(.char("c"), on: screen)
        let shown = drawn(screen, width: 80, height: 24)
        XCTAssertTrue(shown.contains(t("Colour %d becomes:", 1)), shown)
        let colour = try XCTUnwrap(screen.picture.shown.palette[0].colour)
        XCTAssertTrue(shown.contains(colour), "the palette beside the canvas")
    }

    func testEnterDoesNotThrowUnsavedWorkAway() async throws {
        let screen = try editor(.polygon, 0x16)
        press(.char("]"), .char(" "), on: screen)
        XCTAssertTrue(screen.picture.isDirty)
        press(.esc, on: screen)
        if case .pop = press(.enter, on: screen) { XCTFail("left on Enter") }
        if case .pop = press(.char("y"), on: screen) {} else { XCTFail("y leaves") }
    }

    func testASaveKeepsWhatAnotherProgramHasWritten() async throws {
        let screen = try editor(.polygon, 0x16)
        try changeOutside { "; from outside\n" + $0 }
        press(.char("]"), .char(" "), .ctrl("s"), on: screen)
        XCTAssertFalse(screen.notice.isError, screen.notice.text ?? "")
        XCTAssertFalse(screen.picture.isDirty)
        XCTAssertTrue(try content().contains("; from outside\n"))
        XCTAssertEqual(TypSource.parse(try content()).section(.polygon, 0x16)?.picture?.rows, screen.picture.shown.rows)
    }

    func testTheSelectedColourIsAlwaysOneOfThePalette() async throws {
        let screen = try editor(.point, 0x2a00)
        press(.char("a"), .char("1"), .char("2"), .char("3"), .char("4"), .char("5"), .char("6"), .enter, on: screen)
        XCTAssertEqual(screen.selected, screen.picture.shown.palette.count - 1, "the new one is painted with")
        press(.char("u"), on: screen)
        XCTAssertLessThan(screen.selected, screen.picture.shown.palette.count)
    }

    private func editor(_ kind: MapElementKind, _ code: Int) throws -> PixelEditorScreen {
        let screen = try XCTUnwrap(PixelEditorScreen(style: style, kind: kind, code: code, onSaved: {}))
        drawn(screen)
        return screen
    }

    /// A new night starts as a copy of the day.
    func testANewNightKeepsTheSelectedColour() async throws {
        let screen = try editor(.point, 0x2a00)
        press(.char("2"), on: screen)
        XCTAssertEqual(screen.selected, 1)
        press(.char("n"), on: screen)
        XCTAssertTrue(screen.picture.showsNight)
        XCTAssertEqual(screen.selected, 1)
    }

    /// The first ^S is refused, the 2nd one saves.
    func testADrawingChangedOutsideIsNotWrittenOverAtOnce() async throws {
        let screen = try editor(.polygon, 0x16)
        press(.char("]"), .char(" "), on: screen)
        try TypLibrary.edit(library) {
            try TypColourEdit.setColour(in: $0, kind: .polygon, code: 0x16, colourIndex: 0, to: "#123456", tag: "Xpm")
        }
        let before = try content()
        press(.ctrl("s"), on: screen)
        XCTAssertTrue(screen.notice.isError)
        XCTAssertTrue(screen.picture.isDirty)
        XCTAssertEqual(try content(), before)
        let was = L10n.current
        defer { L10n.use(was) }
        for language in Lang.allCases {
            L10n.use(language)
            let said = t("not saved: the drawing was changed outside — ^S again replaces it")
            XCTAssertLessThanOrEqual(Text.cellWidth(said), 76, "whole on 80 columns")
        }
        L10n.use(was)
        let shown = try XCTUnwrap(screen.notice.text)
        XCTAssertTrue(drawn(screen, width: 80, height: 24).contains(shown), "the key is seen")
        press(.ctrl("s"), on: screen)
        XCTAssertFalse(screen.notice.isError, screen.notice.text ?? "")
        XCTAssertNotEqual(try content(), before)
        // Its own save does not count as a change by another program.
        press(.char("u"), .char("]"), .char(" "), .ctrl("s"), on: screen)
        XCTAssertFalse(screen.notice.isError, screen.notice.text ?? "")
    }

    func testAStrokeGoesOnAfterAnUndoAndIsUndone() async throws {
        let screen = try editor(.point, 0x2a00)
        press(.char("]"), on: screen)
        let origin = screen.layout.canvas, before = screen.picture.shown
        func at(_ x: Int, _ action: MouseEvent.Action) -> KeyEvent {
            .mouse(MouseEvent(action: action, x: origin.x + x * 2, y: origin.y, isPrimary: true))
        }
        press(at(0, .press), at(1, .drag), .char("u"), at(2, .drag), at(3, .drag), on: screen)
        XCTAssertNotEqual(screen.picture.shown, before)
        press(.char("u"), on: screen)
        XCTAssertEqual(screen.picture.shown, before)
    }

    func testControlCAndYesQuit() async throws {
        let screen = try editor(.point, 0x2a00)
        press(.char("]"), .char(" "), .ctrl("c"), on: screen)
        if case .quit = press(.char("y"), on: screen) {} else { XCTFail("back instead") }
    }

    func testControlCInAPromptAsksAboutUnsavedPixels() async throws {
        let screen = try editor(.point, 0x2a00)
        press(.char("]"), .char(" "), .char("c"), on: screen)
        if case .none = press(.ctrl("c"), on: screen) {} else { XCTFail("the pixels are lost") }
        if case .quit = press(.char("y"), on: screen) {} else { XCTFail("back instead") }
    }

    /// Its first pixel has the colour already.
    func testAStrokeWithoutAChangeAtItsStartIsUndone() async throws {
        let screen = try editor(.point, 0x2a00)
        press(.char("]"), on: screen)
        let origin = screen.layout.canvas
        func at(_ x: Int, _ action: MouseEvent.Action) -> KeyEvent {
            .mouse(MouseEvent(action: action, x: origin.x + x * 2, y: origin.y, isPrimary: true))
        }
        press(at(0, .press), on: screen)
        let before = screen.picture.shown
        press(at(0, .press), at(1, .drag), at(2, .drag), on: screen)
        XCTAssertNotEqual(screen.picture.shown, before)
        press(.char("u"), on: screen)
        XCTAssertEqual(screen.picture.shown, before)
    }
}
