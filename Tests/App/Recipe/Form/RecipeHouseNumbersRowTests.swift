import XCTest

@testable import kmap

/// House numbers are only for the address search: without the index the row has no choice, and the
/// earlier one is kept.
@MainActor
final class RecipeHouseNumbersRowTests: XCTestCase {
    private var ctx: AppContext!

    override func setUp() {
        MainActor.assumeIsolated {
            super.setUp()
            ctx = AppContext()
        }
    }

    func testWithTheIndexOffTheRowHasNothingToChoose() async {
        let form = RecipeFormFixture.form()
        form.recipe.houseNumbers = true
        form.recipe.searchIndex = false
        XCTAssertNil(RecipeFormChoices(form: form, ctx: ctx).choice(for: .houseNumbers))
        XCTAssertEqual(RecipeFormFixture.text(.houseNumbers, in: form), "—")
        XCTAssertFalse(form.recipe.writesHouseNumbers)
    }

    func testTheIndexBackOnBringsTheEarlierChoiceBack() async {
        let form = RecipeFormFixture.form()
        form.recipe.houseNumbers = true
        form.recipe.searchIndex = false
        form.recipe.searchIndex = true
        XCTAssertNotNil(RecipeFormChoices(form: form, ctx: ctx).choice(for: .houseNumbers))
        XCTAssertEqual(RecipeFormFixture.text(.houseNumbers, in: form), t("on"))
        XCTAssertTrue(form.recipe.writesHouseNumbers)
    }
}
