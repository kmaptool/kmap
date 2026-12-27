import XCTest

@testable import kmap

final class TheirPaintTests: XCTestCase {
    func testAPaintedNumberStandsUnlessItMeansSomethingElse() {
        let paint = TheirPaint(
            typDefined: [.point: [0x2f01, 0x2c01, 0x0600]],
            verdicts: [DeriveKeys.code(.point, 0x2c01): CodeVerdict(agrees: false, meaning: "a hotel")]
        )
        XCTAssertTrue(paint.stands(0x2f01, .point))
        XCTAssertFalse(paint.stands(0x2c01, .point))
        XCTAssertTrue(paint.covers(0x2c01, .point))
        XCTAssertFalse(paint.stands(0x2f01, .line))
        XCTAssertFalse(paint.stands(0x2f02, .point))
        XCTAssertTrue(paint.stands(0x06, .point), "a bare type")
        XCTAssertTrue(paint.stands(0x0300, .point), "a settlement")
    }
}
