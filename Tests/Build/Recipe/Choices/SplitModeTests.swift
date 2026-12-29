import XCTest

@testable import kmap

final class SplitModeTests: RecipeTestCase {
    func testTheSplitModeSurvivesBeingStoredAsAWordAndANumber() {
        for mode in [SplitMode.fitCard, .perRegion, .perCountry, .count(3)] {
            let restored = SplitMode(settingsID: mode.settingsID, count: mode.fileCount)
            XCTAssertEqual(restored, mode, mode.settingsID)
        }
    }

    func testAnUnknownStoredModeFallsBackToTheAutomaticOne() {
        XCTAssertEqual(SplitMode(settingsID: "whatever", count: 0), .fitCard)
        XCTAssertEqual(SplitMode(settingsID: "", count: 0), .fitCard)
        XCTAssertEqual(SplitMode(settingsID: "custom", count: 0), .count(1))
        XCTAssertEqual(SplitMode(settingsID: "custom", count: -5), .count(1))
    }

    func testOnlyTheCountedModeCarriesANumber() {
        XCTAssertEqual(SplitMode.fitCard.fileCount, 0)
        XCTAssertEqual(SplitMode.perRegion.fileCount, 0)
        XCTAssertEqual(SplitMode.count(4).fileCount, 4)
        XCTAssertEqual(SplitMode.count(1).label, "1 file")
        XCTAssertEqual(SplitMode.count(4).label, "4 files")
    }
}
