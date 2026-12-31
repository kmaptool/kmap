import XCTest

@testable import kmap

/// A form taller than the terminal scrolls to the selected row.
@MainActor
final class RecipeFormViewTests: XCTestCase {
    private var ctx: AppContext!

    override func setUp() {
        MainActor.assumeIsolated {
            super.setUp()
            ctx = AppContext()
        }
    }

    private func screen(_ form: RecipeForm, height: Int) -> String {
        let surface = Surface()
        surface.resize(80, height)
        surface.clear(ctx.theme.base)
        RecipeFormView(form: form, ctx: ctx).draw(into: surface, rect: Rect(x: 2, y: 2, w: 76, h: height - 4))
        return stripControlSequences(surface.compose())
    }

    func testTheSaveButtonIsDrawnOnAShortTerminalWhenSelected() async {
        let form = RecipeFormFixture.form()
        XCTAssertFalse(screen(form, height: 24).contains(t("Save profile")), "the form is taller than 20 rows")
        form.list.selected = form.fields.count - 1
        XCTAssertTrue(screen(form, height: 24).contains(t("Save profile")))
        // Back at the top the first field is visible and the button is not.
        form.list.selected = 0
        let top = screen(form, height: 24)
        XCTAssertTrue(top.contains(form.fields[0].label))
        XCTAssertFalse(top.contains(t("Save profile")))
    }

    func testATallTerminalDrawsTheWholeFormWithoutScrolling() async {
        let form = RecipeFormFixture.form()
        form.list.selected = form.fields.count - 1
        let whole = screen(form, height: 44)
        XCTAssertTrue(whole.contains(t("Save profile")))
        XCTAssertTrue(whole.contains(form.fields[0].label))
        XCTAssertEqual(form.scroll, 0)
    }

    /// A blank column before the scroll bar keeps the values clear of it.
    func testNoValueRunsUnderTheScrollBar() async {
        let form = RecipeFormFixture.form()
        let surface = Surface()
        surface.resize(80, 20)
        surface.clear(ctx.theme.base)
        let rect = Rect(x: 2, y: 2, w: Layout.formWidth, h: 16)
        RecipeFormView(form: form, ctx: ctx).draw(into: surface, rect: rect)
        for y in rect.y..<rect.maxY {
            XCTAssertEqual(surface.cell(rect.maxX - 2, y)?.ch, " ", "row \(y) touches the bar")
        }
    }
}
