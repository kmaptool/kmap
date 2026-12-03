import XCTest

@testable import kmap

final class SplitTroubleTests: XCTestCase {
    func testEveryRefusalSaysWhyInTheWordsPeopleAreShown() {
        XCTAssertEqual(ErrorWords.of(SplitTrouble.empty), "the extract holds no nodes")
        XCTAssertTrue(ErrorWords.of(SplitTrouble.tooManyAreas(5000, most: 4096)).contains("the most is 4096"))
        XCTAssertTrue(ErrorWords.of(SplitTrouble.tooManyTileSets).contains("build the region in parts"))
        XCTAssertTrue(ErrorWords.of(SplitTrouble.tooThin(area: 7)).contains("area 7"))
        XCTAssertTrue(ErrorWords.of(SplitTrouble.overlapTooWide(4096)).contains("4096"))
        XCTAssertTrue(ErrorWords.of(SplitTrouble.tooManyInputs(20_000)).contains("20000"))
    }
}
