import XCTest

@testable import kmap

final class OutputFormatTests: RecipeTestCase {
    func testEachFormatSaysWhichOutputsItWrites() {
        XCTAssertTrue(OutputFormat.img.writesCardFiles)
        XCTAssertFalse(OutputFormat.img.writesGmap)
        XCTAssertFalse(OutputFormat.gmap.writesCardFiles)
        XCTAssertTrue(OutputFormat.gmap.writesGmap)
        XCTAssertTrue(OutputFormat.both.writesCardFiles)
        XCTAssertTrue(OutputFormat.both.writesGmap)
    }

    func testTheFormatIsStoredAndTypedAsTheWordTheFlagTakes() {
        // The same word as in `--format`.
        XCTAssertEqual(OutputFormat.allCases.map(\.rawValue), ["img", "gmap", "both"])
        XCTAssertEqual(BuildChoices().format, "img", "a fresh profile writes card files")
        XCTAssertNil(OutputFormat(rawValue: "folder"), "an unknown word is refused, not guessed")
    }
}
