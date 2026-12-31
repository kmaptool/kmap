import XCTest

@testable import kmap

final class DrawOrderTargetTests: XCTestCase {
    /// 0x01 on level 1, 0x02 on levels 1 and 3.
    private let source = TypSource.parse("[_drawOrder]\nType=0x01,1\nType=0x02,1\nType=0x02,3\n[end]\n")

    func testAStepIsFromTheLevelOnTheScreen() throws {
        XCTAssertEqual(try DrawOrderTarget.step(1, from: 1).level(for: 0x01, in: source), 2)
        XCTAssertEqual(try DrawOrderTarget.step(-1, from: 3).level(for: 0x02, in: source), 2)
        XCTAssertEqual(try DrawOrderTarget.step(1, from: 7).level(for: 0x01, in: source), 2, "of the file by now")
        XCTAssertEqual(try DrawOrderTarget.step(-1, from: nil).level(for: 0x05, in: source), 1)
    }

    func testAStepStopsAtTheEnds() {
        XCTAssertThrowsError(try DrawOrderTarget.step(-1, from: 1).level(for: 0x01, in: source))
        XCTAssertThrowsError(try DrawOrderTarget.step(1, from: 3).level(for: 0x02, in: source))
    }

    /// At most 1 above the others.
    func testATypedLevelIsInTheTable() throws {
        XCTAssertEqual(try DrawOrderTarget.typed("4").level(for: 0x01, in: source), 4)
        for text in ["5", "0", "-1", "", "a"] {
            XCTAssertThrowsError(try DrawOrderTarget.typed(text).level(for: 0x01, in: source), text)
        }
    }

    /// Past 32 bits, as in a damaged file. mkgmap does not read it either.
    func testAnImpossibleLevelIsNone() throws {
        let source = TypSource.parse("[_drawOrder]\nType=0x01,1\nType=0x02,\(Int.max)\n[end]\n")
        XCTAssertEqual(source.drawOrder.map(\.level), [1, 0])
        XCTAssertEqual(try DrawOrderTarget.step(1, from: 0).level(for: 0x02, in: source), 1)
    }
}
