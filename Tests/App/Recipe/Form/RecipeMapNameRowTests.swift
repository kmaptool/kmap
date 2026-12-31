import XCTest

@testable import kmap

/// The Map name row on the build form.
@MainActor
final class RecipeMapNameRowTests: XCTestCase {
    private var ctx: AppContext!

    override func setUp() async throws {
        ctx = AppContext()
    }

    private func form() -> RecipeForm {
        let form = RecipeFormFixture.form()
        form.list.selected = form.fields.firstIndex(of: .productName) ?? 0
        return form
    }

    /// Replaces the content of the row with `text` and accepts it.
    private func type(_ text: String, into form: RecipeForm) {
        _ = form.handle(.enter, ctx: ctx)
        for _ in 0..<ProductName.limit { _ = form.handle(.backspace, ctx: ctx) }
        for c in text { _ = form.handle(.char(c), ctx: ctx) }
        _ = form.handle(.enter, ctx: ctx)
    }

    func testATypedNameIsTakenTrimmed() async throws {
        let form = form()
        XCTAssertEqual(RecipeFormFixture.text(.productName, in: form), ProductName.byDefault)
        type(" Lorem Ipsum Map ", into: form)
        XCTAssertEqual(form.recipe.productName, "Lorem Ipsum Map")
        XCTAssertEqual(RecipeFormFixture.text(.productName, in: form), "Lorem Ipsum Map")
        XCTAssertEqual(RecipeChoices.of(form.recipe).productName, "Lorem Ipsum Map", "saved with the profile")
    }

    func testWhatTheHeaderCannotHoldIsNotTaken() async throws {
        let form = form()
        _ = form.handle(.enter, ctx: ctx)
        for c in "Карта Map" { _ = form.handle(.char(c), ctx: ctx) }
        XCTAssertNotNil(form.message, "a character not taken is said")
        _ = form.handle(.enter, ctx: ctx)
        XCTAssertEqual(form.recipe.productName, "kmap Map")
        XCTAssertNil(form.message, "said while typing, gone once a name is taken")
        _ = form.handle(.enter, ctx: ctx)
        _ = form.handle(.backspace, ctx: ctx)
        _ = form.handle(.backspace, ctx: ctx)
        _ = form.handle(.backspace, ctx: ctx)
        _ = form.handle(.paste(String(repeating: "x", count: 40)), ctx: ctx)
        let full = RecipeFormFixture.text(.productName, in: form)
        XCTAssertTrue(full.hasSuffix("30/30"), full)
        XCTAssertEqual(form.message, t("a map name is at most %d characters long", ProductName.limit))
        _ = form.handle(.enter, ctx: ctx)
        XCTAssertEqual(form.recipe.productName.count, ProductName.limit)
    }

    /// A line copied from a file ends in a line break, which is dropped without a message.
    func testAPastedLineIsTakenWithoutItsLineBreak() async throws {
        let form = form()
        _ = form.handle(.enter, ctx: ctx)
        for _ in 0..<ProductName.limit { _ = form.handle(.backspace, ctx: ctx) }
        _ = form.handle(.paste("Lorem Ipsum Map\r\n"), ctx: ctx)
        XCTAssertNil(form.message)
        _ = form.handle(.enter, ctx: ctx)
        XCTAssertEqual(form.recipe.productName, "Lorem Ipsum Map")
    }

    func testTheRowOpensOnKmapAndFallsBackToIt() async throws {
        let form = form()
        _ = form.handle(.enter, ctx: ctx)
        XCTAssertTrue(RecipeFormFixture.text(.productName, in: form).hasPrefix("kmap▏"), "opens on the default")
        _ = form.handle(.enter, ctx: ctx)
        XCTAssertEqual(form.recipe.productName, "", "kmap kept as it is is no name of its own")
        XCTAssertEqual(RecipeChoices.of(form.recipe).productName, "", "nothing to save in the profile")

        type("Lorem", into: form)
        _ = form.handle(.enter, ctx: ctx)
        _ = form.handle(.char("x"), ctx: ctx)
        _ = form.handle(.char("я"), ctx: ctx)
        _ = form.handle(.esc, ctx: ctx)
        XCTAssertEqual(form.recipe.productName, "Lorem", "escape keeps the old name")
        XCTAssertNil(form.message, "and what was said of the typing goes with it")
        // An empty name is kmap again.
        type("", into: form)
        XCTAssertEqual(form.recipe.productName, "")
        XCTAssertEqual(RecipeFormFixture.text(.productName, in: form), ProductName.byDefault)
    }
}
