import XCTest

@testable import kmap

/// The Map name row on the build form: typed in, and only what the header can hold.
@MainActor
final class RecipeMapNameRowTests: XCTestCase {
    private var ctx: AppContext!

    override func setUp() async throws {
        ctx = AppContext()
    }

    private func form() -> RecipeForm {
        let region = Region(id: "", name: "", parentID: nil, pbfURL: nil, bbox: .empty, boxes: [])
        let style = MapStyle(
            id: "plain",
            name: "Plain",
            summary: "",
            origin: .builtin,
            styleDirectory: nil,
            typURL: nil,
            familyID: 6324,
            productID: 1
        )
        let recipe = BuildRecipe(region: region, style: style, outputDirectory: URL(fileURLWithPath: "/tmp"))
        let form = RecipeForm(mode: .profile, recipe: recipe)
        form.list.selected = form.fields.firstIndex(of: .productName) ?? 0
        return form
    }

    /// Opens the row, clears what it holds, types `text` and accepts it.
    private func type(_ text: String, into form: RecipeForm) {
        _ = form.handle(.enter, ctx: ctx)
        for _ in 0..<BuildRecipe.productNameLimit { _ = form.handle(.backspace, ctx: ctx) }
        for c in text { _ = form.handle(.char(c), ctx: ctx) }
        _ = form.handle(.enter, ctx: ctx)
    }

    func testATypedNameIsTakenTrimmed() async throws {
        let form = form()
        XCTAssertEqual(form.value(for: .productName), BuildRecipe.defaultProductName)
        type(" Lorem Ipsum Map ", into: form)
        XCTAssertEqual(form.recipe.productName, "Lorem Ipsum Map")
        XCTAssertEqual(form.value(for: .productName), "Lorem Ipsum Map")
        XCTAssertEqual(form.recipe.choices.productName, "Lorem Ipsum Map", "saved with the profile")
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
        XCTAssertTrue(form.value(for: .productName).hasSuffix("30/30"), form.value(for: .productName))
        XCTAssertEqual(form.message, t("a map name is at most %d characters long", BuildRecipe.productNameLimit))
        _ = form.handle(.enter, ctx: ctx)
        XCTAssertEqual(form.recipe.productName.count, BuildRecipe.productNameLimit)
    }

    /// A line copied from a file ends in a line break: the name is taken without it, and
    /// nothing is said.
    func testAPastedLineIsTakenWithoutItsLineBreak() async throws {
        let form = form()
        _ = form.handle(.enter, ctx: ctx)
        for _ in 0..<BuildRecipe.productNameLimit { _ = form.handle(.backspace, ctx: ctx) }
        _ = form.handle(.paste("Lorem Ipsum Map\r\n"), ctx: ctx)
        XCTAssertNil(form.message)
        _ = form.handle(.enter, ctx: ctx)
        XCTAssertEqual(form.recipe.productName, "Lorem Ipsum Map")
    }

    func testTheRowOpensOnKmapAndFallsBackToIt() async throws {
        let form = form()
        _ = form.handle(.enter, ctx: ctx)
        XCTAssertTrue(form.value(for: .productName).hasPrefix("kmap▏"), "opens on the default")
        _ = form.handle(.enter, ctx: ctx)
        XCTAssertEqual(form.recipe.productName, "", "kmap kept as it is is no name of its own")
        XCTAssertEqual(form.recipe.choices.productName, "", "nothing to save in the profile")

        type("Lorem", into: form)
        _ = form.handle(.enter, ctx: ctx)
        _ = form.handle(.char("x"), ctx: ctx)
        _ = form.handle(.char("я"), ctx: ctx)
        _ = form.handle(.esc, ctx: ctx)
        XCTAssertEqual(form.recipe.productName, "Lorem", "escape keeps the old name")
        XCTAssertNil(form.message, "and what was said of the typing goes with it")
        // Emptied, the row is kmap again.
        type("", into: form)
        XCTAssertEqual(form.recipe.productName, "")
        XCTAssertEqual(form.value(for: .productName), BuildRecipe.defaultProductName)
    }
}
