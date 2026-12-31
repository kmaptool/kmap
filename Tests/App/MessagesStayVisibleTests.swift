import XCTest

@testable import kmap

/// A message after a key, as a refusal, a question or a failed save, is visible on usual terminal
/// sizes.
@MainActor
final class MessagesStayVisibleTests: LibraryStyleTestCase {
    func testASettingsRefusalIsDrawn() async {
        for (width, height) in [(80, 24), (80, 26), (110, 40)] {
            let screen = SettingsScreen()
            _ = drawn(screen, width: width, height: height)
            let fields = SettingsField.allCases
            for _ in 0..<(fields.firstIndex(of: .work) ?? 0) { _ = screen.handle(.down, ctx: ctx) }
            _ = screen.handle(.enter, ctx: ctx)
            for _ in 0..<300 { _ = screen.handle(.backspace, ctx: ctx) }
            type("relative/" + String(repeating: "folder/", count: 12), into: screen)
            _ = screen.handle(.enter, ctx: ctx)
            XCTAssertTrue(
                drawn(screen, width: width, height: height).contains("start it at the root"),
                "\(width)x\(height)"
            )
        }
    }

    /// A question must be drawn whole, or its key must not work.
    func testTheToolchainsQuestionIsDrawnWhole() async {
        let ids = [ToolID.java, .mkgmap, .patch, .sea, .bounds, .unzip]
        ctx = ToolsFixture.context(with: ids.map { ToolsFixture.tool($0, isReady: true, removable: true) })
        for height in 20...44 {
            for width in [80, 110, 140] {
                let screen = ToolchainScreen()
                _ = drawn(screen, width: width, height: height)
                _ = screen.handle(.down, ctx: ctx)
                _ = screen.handle(.down, ctx: ctx)
                _ = screen.handle(.char("x"), ctx: ctx)
                XCTAssertTrue(drawn(screen, width: width, height: height).contains("(y/n)"), "\(width)x\(height)")
            }
        }
    }

    func testATypeEditorRefusalIsDrawnWithAFullList() async throws {
        for (width, height) in [(80, 24), (110, 40)] {
            let screen = TypeEditScreen(style: style, kind: .point, code: TypFixture.iconCode, onEdited: {})
            _ = drawn(screen, width: width, height: height)
            let colour = try XCTUnwrap(
                screen.fields.firstIndex { if case .colourPair = $0 { return true } else { return false } }
            )
            moveDown(screen, by: colour)
            _ = screen.handle(.enter, ctx: ctx)
            for _ in 0..<20 { _ = screen.handle(.backspace, ctx: ctx) }
            type("zzz", into: screen)
            _ = screen.handle(.enter, ctx: ctx)
            let said = String(screen.notice.text?.prefix(15) ?? "@@")
            XCTAssertTrue(drawn(screen, width: width, height: height).contains(said), "\(width)x\(height)")
        }
    }

    func testATypeBrowserNoticeShowsWithThePreviewOpen() async {
        let screen = TypeBrowserScreen(document: StyleDocument.load(style), kind: .polygon)
        _ = drawn(screen, width: 110, height: 40)
        for _ in 0..<50 where screen.folding.rows[safe: screen.list.selected]?.isStyled != true {
            _ = screen.handle(.down, ctx: ctx)
        }
        _ = screen.handle(.char("p"), ctx: ctx)
        _ = screen.handle(.char("a"), ctx: ctx)
        let said = String(screen.notice.text?.prefix(15) ?? "@@")
        XCTAssertTrue(drawn(screen, width: 110, height: 40).contains(said))
    }

    /// The palette scrolls to the current colour.
    func testTheColourPaintedWithIsInSight() async throws {
        let screen = try XCTUnwrap(
            PixelEditorScreen(style: style, kind: .point, code: TypFixture.iconCode, onSaved: {})
        )
        _ = drawn(screen, width: 80, height: 24)
        _ = screen.handle(.tab, ctx: ctx)
        for _ in 0..<30 { _ = screen.handle(.down, ctx: ctx) }
        XCTAssertEqual(screen.selected, screen.picture.shown.palette.count - 1)
        let colour = try XCTUnwrap(screen.picture.shown.palette.last?.colour ?? t("none"))
        XCTAssertTrue(drawn(screen, width: 80, height: 24).contains(colour))
        XCTAssertGreaterThanOrEqual(screen.selected, screen.layout.firstColour)
        XCTAssertLessThan(screen.selected, screen.layout.firstColour + screen.layout.shownColours)
    }
}
