import XCTest

@testable import kmap

final class ProfileTextTests: XCTestCase {
    private let store = SettingsStore()

    func testALineNamesWhatIsSet() {
        var choices = BuildChoices()
        choices.styleID = "plain"
        choices.contours = false
        choices.demLayer = false
        choices.splitMode = "custom"
        choices.parts = 3
        choices.hiddenFeatures = ["a", "b"]
        choices.format = "both"
        XCTAssertEqual(
            ProfileText.line(choices),
            "style plain · no contours · no DEM · levels \(choices.levelsID) · labels local · code page by region"
                + " · split custom 3 · format both · hides a,b"
        )
    }

    func testARowForEveryFlagOfAProfile() {
        var choices = BuildChoices()
        choices.hiddenFeatures = ["a"]
        let labels = Set(ProfileText.rows(BuildProfile(name: "x", choices: choices), store: store).map(\.0))
        // Part of the row of another.
        let inside: Set<String> = ["interval", "parts", "land-overlap", "lean-index"]
        let flags = BuildOptionNames.profile.subtracting(inside).filter { !$0.hasPrefix("no-") }
        XCTAssertEqual(labels.subtracting(["name"]), flags)
    }
}
