import XCTest

@testable import kmap

/// The rectangles screens are laid out with.
final class RectTests: XCTestCase {
    func testInsettingPullsInFromEverySide() {
        let panel = Rect(x: 0, y: 0, w: 20, h: 10).inset(by: 2)
        XCTAssertEqual([panel.x, panel.y, panel.w, panel.h], [2, 2, 16, 6])
        let wide = Rect(x: 5, y: 5, w: 20, h: 10).inset(dx: 3, dy: 1)
        XCTAssertEqual([wide.x, wide.y, wide.w, wide.h], [8, 6, 14, 8])
    }

    func testInsettingPastTheMiddleGivesNothingRatherThanANegativeWidth() {
        // A narrow terminal: a box inset by more than it holds would draw backwards.
        let gone = Rect(x: 0, y: 0, w: 4, h: 2).inset(by: 3)
        XCTAssertEqual(gone.w, 0)
        XCTAssertEqual(gone.h, 0)
    }

    func testSplittingKeepsEveryColumnAndRowBetweenTheTwoHalves() {
        let (left, rest) = Rect(x: 0, y: 0, w: 30, h: 10).splitLeft(10)
        XCTAssertEqual(left.w + rest.w, 30)
        XCTAssertEqual(rest.x, left.maxX)
        let (top, below) = Rect(x: 0, y: 0, w: 30, h: 10).splitTop(3)
        XCTAssertEqual(top.h + below.h, 10)
        XCTAssertEqual(below.y, top.maxY)
    }

    func testSplittingOffMoreThanThereIsLeavesAnEmptyRemainder() {
        let (left, rest) = Rect(x: 0, y: 0, w: 8, h: 4).splitLeft(20)
        XCTAssertEqual(left.w, 8)
        XCTAssertEqual(rest.w, 0)
        let (top, below) = Rect(x: 0, y: 0, w: 8, h: 4).splitTop(-3)
        XCTAssertEqual(top.h, 0)
        XCTAssertEqual(below.h, 4)
    }
}
