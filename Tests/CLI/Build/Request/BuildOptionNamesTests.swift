import XCTest

@testable import kmap

final class BuildOptionNamesTests: XCTestCase {
    func testASwitchOfAProfileHasBothForms() {
        for name in ["contours", "dem", "word-index", "custom-pois"] {
            XCTAssertTrue(BuildOptionNames.profile.isSuperset(of: [name, "no-" + name]), name)
        }
        XCTAssertTrue(BuildOptionNames.profile.contains("lean-index"))
        XCTAssertFalse(BuildOptionNames.profile.contains("keep-work"), "it belongs to 1 build")
    }

    func testOnlyAnOptionWithAValueTakesTheNextWord() {
        XCTAssertTrue(BuildOptionNames.valued.isSuperset(of: ["interval", "out", "map-name", "repair-radius"]))
        XCTAssertTrue(BuildOptionNames.valued.isDisjoint(with: BuildOptionNames.switches))
        XCTAssertTrue(BuildOptionNames.valued.isDisjoint(with: ["descriptions", "json", "verbose"]))
    }

    func testAnOptionOfNeitherIsUnknown() {
        XCTAssertEqual(BuildOptionNames.unknown(in: CLIFlags(["--zz", "--dem", "--out=x", "--aa=1"])), ["aa", "zz"])
    }
}
