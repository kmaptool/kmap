import XCTest

@testable import kmap

final class ChoicesEditTests: XCTestCase {
    /// Every choice differs from the default.
    private var changed: BuildChoices {
        var out = BuildChoices()
        (out.styleID, out.contours, out.contourInterval, out.demLayer) = ("a", false, 50, false)
        (out.fixSummits, out.demSources, out.levelsID) = (false, "srtm3", LevelsProfile.standard.id)
        (out.labelLanguageID, out.codePage, out.routable, out.healRoadEnds) = ("ru", 1251, false, true)
        (out.searchIndex, out.splitNameIndex, out.houseNumbers, out.generateSea) = (false, false, false, false)
        (out.zoomPlanID, out.productName, out.descriptions, out.customPOIs) = ("plan", "Lorem", "gpx", true)
        (out.hiddenFeatures, out.splitMode, out.parts, out.format) = (["gate"], "parts", 3, "gmap")
        (out.theme, out.shapeOverlap, out.landOverlap) = ("day", 256, 128)
        return out
    }

    private func values(_ choices: BuildChoices) -> [String: String] {
        Dictionary(uniqueKeysWithValues: Mirror(reflecting: choices).children.map { ($0.label ?? "", "\($0.value)") })
    }

    func testEveryEditedChoiceIsApplied() {
        let old = BuildChoices(), new = changed, before = values(old)
        for (name, value) in values(new) { XCTAssertNotEqual(value, before[name], "\(name) is not changed here") }
        XCTAssertEqual(ChoicesEdit(old: old, new: new).applied(to: old), new)
        XCTAssertFalse(ChoicesEdit(old: old, new: new).isEmpty)
    }

    func testTheOtherChoicesStayAsTheyAreNow() {
        let old = BuildChoices(), now = changed
        XCTAssertTrue(ChoicesEdit(old: old, new: old).isEmpty)
        XCTAssertEqual(ChoicesEdit(old: old, new: old).applied(to: now), now)
        var new = old, wanted = now
        (new.contourInterval, wanted.contourInterval) = (5, 5)
        XCTAssertEqual(ChoicesEdit(old: old, new: new).applied(to: now), wanted)
    }

    /// A plan is of its own ladder, a number of files is of 1 mode, and the land may not overlap more
    /// than the rest.
    func testChoicesThatGoTogetherStayTogether() {
        let old = BuildChoices()
        var new = old
        new.zoomPlanID = "mine"
        let applied = ChoicesEdit(old: old, new: new).applied(to: changed)
        XCTAssertEqual([applied.zoomPlanID, applied.levelsID], ["mine", old.levelsID])
        new = old
        new.splitMode = "custom"
        let split = ChoicesEdit(old: old, new: new).applied(to: changed)
        XCTAssertEqual(split.splitMode, "custom")
        XCTAssertEqual(split.parts, 1, "as shown, not as in the file")
        new = old
        new.landOverlap = 1024
        XCTAssertEqual(ChoicesEdit(old: old, new: new).applied(to: changed).landOverlap, 256)
    }

    /// Without the choices of the file all are written.
    func testUnknownOldChoicesAreAnEdit() {
        let edit = ChoicesEdit(old: nil, new: BuildChoices())
        XCTAssertFalse(edit.isEmpty)
        XCTAssertEqual(edit.applied(to: changed), BuildChoices())
    }
}
