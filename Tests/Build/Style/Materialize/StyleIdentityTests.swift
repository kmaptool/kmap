import XCTest

@testable import kmap

final class StyleIdentityTests: XCTestCase {
    private func plan(_ name: String) -> ZoomPlan {
        var plan = ZoomPlan(id: name, name: name, levelsID: LevelsProfile.smooth.id)
        plan.windows["trails"] = ZoomWindow(finest: 2, coarsest: 0)
        plan.windows["woodland"] = ZoomWindow(finest: 1, coarsest: 3)
        return plan
    }

    private func sheet(_ text: String, typ: TypSource? = nil) -> RecoveredSheet { RecoveredSheet(text: text, typ: typ) }

    func testAPlanIsKnownByItsWindowsNotItsName() {
        XCTAssertEqual(StyleIdentity.zoom(.asMeasured), "")
        XCTAssertEqual(StyleIdentity.zoom(plan("First")), "+zoom-trails0-2,woodland1-3")
        XCTAssertEqual(StyleIdentity.zoom(plan("First")), StyleIdentity.zoom(plan("Second")))
    }

    func testTheZoomLevelsCountOnlyWhereSomethingIsFittedToThem() {
        let smooth = StyleChoices(zoom: (.asMeasured, .smooth)), standard = StyleChoices(zoom: (.asMeasured, .standard))
        XCTAssertEqual(StyleIdentity.base(smooth), StyleIdentity.base(standard))
        XCTAssertNotEqual(
            StyleIdentity.recovered(smooth, sheet: sheet("x")),
            StyleIdentity.recovered(standard, sheet: sheet("x"))
        )
        XCTAssertNotEqual(
            StyleIdentity.base(StyleChoices(zoom: (plan("a"), .smooth))),
            StyleIdentity.base(StyleChoices(zoom: (plan("a"), .standard)))
        )
    }

    func testEveryChoiceAndTheSheetMakeOtherRules() {
        let choices = [
            StyleChoices(), StyleChoices(descriptions: .street), StyleChoices(descriptions: .inName),
            StyleChoices(hidden: ["a"]), StyleChoices(hidden: ["a", "b"]), StyleChoices(zoom: (plan("a"), .smooth)),
            StyleChoices(cyrillic: true)
        ]
        let markers =
            choices.map(StyleIdentity.base)
            + ["x", "y"].map { StyleIdentity.recovered(StyleChoices(), sheet: sheet($0)) }
        XCTAssertEqual(Set(markers).count, markers.count)
        XCTAssertTrue(markers.allSatisfy { $0.contains("+kmap-\(Version.number)") })
    }
}
