import XCTest

@testable import kmap

final class XpmBlockTests: XCTestCase {
    private func block(_ width: Int, _ height: Int, rows: [String]) -> XpmBlock {
        XpmBlock(
            width: width,
            height: height,
            declaredColours: 2,
            charsPerPixel: 1,
            palette: [("a", "#222222"), ("b", "#111111")],
            rows: rows
        )
    }

    func testATieOfColoursGoesByTheColour() {
        XCTAssertEqual(block(2, 1, rows: ["ab"]).dominantColour, "#111111")
        XCTAssertEqual(block(2, 1, rows: ["ba"]).dominantColour, "#111111")
        XCTAssertEqual(block(3, 1, rows: ["aba"]).dominantColour, "#222222")
    }

    func testADamagedSizeHasNoPixels() {
        for (width, height) in [(2, -1), (-1, 2), (Int.max, 2), (1 << 20, 2)] {
            XCTAssertFalse(block(width, height, rows: ["ab"]).hasValidSize)
            XCTAssertNil(block(width, height, rows: ["ab"]).pixels())
        }
        XCTAssertTrue(block(2, 1, rows: ["ab"]).hasValidSize)
        XCTAssertTrue(block(0, 0, rows: []).hasValidSize, "colours only")
    }
}
