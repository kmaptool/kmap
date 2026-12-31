import XCTest

@testable import kmap

/// The Format row on the build form.
@MainActor
final class RecipeFormatRowTests: XCTestCase {
    private var ctx: AppContext!

    override func setUp() {
        MainActor.assumeIsolated {
            super.setUp()
            ctx = AppContext()
        }
    }

    func testTheRowOffersTheThreeFormatsAndOpensOnTheCard() async {
        let form = RecipeFormFixture.form()
        let choice = RecipeFormChoices(form: form, ctx: ctx).choice(for: .format)
        XCTAssertEqual(choice?.options, OutputFormat.allCases.map(\.label))
        XCTAssertEqual(choice?.current, 0, "a fresh recipe writes card files")
        XCTAssertTrue(form.fields.contains(.format), "offered in profile mode too")
        XCTAssertTrue(RecipeFormFixture.text(.format, in: form).hasPrefix(OutputFormat.img.label))
    }

    func testAFolderAloneSwitchesTheCuttingRowsOff() async {
        let form = RecipeFormFixture.form()
        _ = RecipeFormChoices(form: form, ctx: ctx).choice(for: .format)?.choose(1)
        XCTAssertEqual(form.recipe.format, .gmap)
        XCTAssertNil(RecipeFormChoices(form: form, ctx: ctx).choice(for: .splitMode), "a folder is never cut")
        XCTAssertNil(RecipeFormChoices(form: form, ctx: ctx).choice(for: .parts))
        XCTAssertEqual(RecipeFormFixture.text(.splitMode, in: form), "—")
        XCTAssertEqual(RecipeFormFixture.text(.parts, in: form), "—")

        _ = RecipeFormChoices(form: form, ctx: ctx).choice(for: .format)?.choose(2)
        XCTAssertEqual(form.recipe.format, .both)
        XCTAssertNotNil(RecipeFormChoices(form: form, ctx: ctx).choice(for: .splitMode), "card files are written again")
        XCTAssertEqual(RecipeFormFixture.text(.splitMode, in: form), SplitMode.fitCard.label)
    }

    func testTheChoiceTravelsIntoTheProfile() async {
        let form = RecipeFormFixture.form()
        _ = RecipeFormChoices(form: form, ctx: ctx).choice(for: .format)?.choose(2)
        XCTAssertEqual(RecipeChoices.of(form.recipe).format, "both")
    }
}
